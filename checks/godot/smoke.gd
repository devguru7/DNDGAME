extends SceneTree
## Black-box transport probe only. Loopback, one fixed combat event, no game assets.
const Rules = preload("res://rules.gd")
const LOCAL := "127.0.0.1"
const N := 6
const TIMEOUT_MS := 22000
const MAGIC := "result/1/17/7/16/9/35"
var wire := ENetConnection.new()
var root_path := OS.get_environment("TB_CHECK_DIR")
var server := OS.get_environment("TB_CHECK_KIND") == "server"
var dtls := OS.get_environment("TB_CHECK_TLS") == "1"
var ticket := OS.get_environment("TB_CHECK_TICKET")
var roster: Dictionary = {}
var members: Dictionary = {}
var results: Dictionary = {}
var passed: Dictionary = {}
var rejected := 0
var casts := 0
var hp := 44
var me := -1
var event_received := false
var duplicate_confirmed := false
var denial_received := false
var finished := false
var failure := ""
var peer: ENetPacketPeer
var stage := "join"

func _initialize() -> void:
    if root_path.is_empty() or not DirAccess.dir_exists_absolute(root_path):
        print("FAIL: use run_checks.py")
        quit(2)
        return
    if server:
        start_server()
    else:
        start_client()
    var deadline := Time.get_ticks_msec() + TIMEOUT_MS
    while failure.is_empty() and not finished and Time.get_ticks_msec() < deadline:
        var item: Array = wire.service(2)
        if item.size() != 4:
            failure = "bad transport event"
            break
        var sender: ENetPacketPeer = item[1]
        match item[0]:
            ENetConnection.EVENT_CONNECT:
                if not server:
                    transmit(sender, "hello/" + ticket)
            ENetConnection.EVENT_RECEIVE:
                var packet := sender.get_packet()
                if packet.size() > 180:
                    failure = "oversized fixture"
                    break
                var data := packet.get_string_from_utf8()
                if server:
                    host_receive(sender, data)
                else:
                    client_receive(data)
            ENetConnection.EVENT_DISCONNECT:
                if not server or not passed.has(sender):
                    failure = "premature disconnection"
            ENetConnection.EVENT_ERROR:
                failure = "transport error"
    if not finished and failure.is_empty():
        failure = "timeout in " + stage
    if not failure.is_empty():
        print("FAIL ",failure)
        quit(1)
    elif server:
        print("PASS server participants=",members.size()," casts=",casts," rejected=",rejected," distinct=",results.size()," hp=",hp," receipts=",passed.size())
        quit(0)
    else:
        print("PASS client=",me," ",MAGIC)
        quit(0)
    wire.destroy()

func start_server() -> void:
    var supplied: Variant = JSON.parse_string(OS.get_environment("TB_CHECK_ROSTER"))
    if not (supplied is Dictionary) or supplied.size() != N:
        failure = "bad test configuration"
        return
    roster = supplied
    if wire.create_host_bound(LOCAL, 0, N, 2) != OK:
        failure = "cannot bind loopback"
        return
    if dtls:
        var crypto := Crypto.new()
        var key := crypto.generate_rsa(2048)
        var cert := crypto.generate_self_signed_certificate(key, "CN=localhost,O=ThirdBell,C=UZ", "20200101000000","20400101000000")
        if cert == null or wire.dtls_server_setup(TLSOptions.server(key,cert)) != OK:
            failure = "DTLS server setup"
            return
        if cert.save(root_path.path_join("local.crt")) != OK:
            failure = "saving test public certificate"
            return
    var port := wire.get_local_port()
    var f := FileAccess.open(root_path.path_join("ready"), FileAccess.WRITE)
    if not f or port <= 0:
        failure = "port discovery"
        return
    f.store_string(str(port))
    f.close()

func start_client() -> void:
    var port := int(FileAccess.get_file_as_string(root_path.path_join("ready")))
    if ticket.is_empty() or port <= 0 or wire.create_host(1,2) != OK:
        failure = "client initialization"
        return
    if dtls:
        var cert := X509Certificate.new()
        if cert.load(root_path.path_join("local.crt")) != OK or wire.dtls_client_setup("localhost",TLSOptions.client(cert)) != OK:
            failure = "DTLS client setup"
            return
    peer = wire.connect_to_host(LOCAL,port,2)
    if peer == null:
        failure = "connect"

func transmit(target: ENetPacketPeer, data: String) -> void:
    if target.send(0, data.to_utf8_buffer(), ENetPacketPeer.FLAG_RELIABLE) != OK:
        failure = "transmit"
    wire.flush()

func host_receive(sender: ENetPacketPeer, data: String) -> void:
    if not members.has(sender):
        var code := data.trim_prefix("hello/")
        if not data.begins_with("hello/") or not roster.has(code):
            failure = "unrecognized test client"
            return
        members[sender] = int(roster[code])
        roster.erase(code)
        transmit(sender, "seat/" + str(members[sender]))
        if members.size() == N:
            stage = "authority"
            for other in members:
                if members[other] == 1:
                    transmit(other,"act")
        return
    var seat := int(members[sender])
    if data == "take":
        if seat != 0:
            rejected += 1
            transmit(sender,"denied")
            return
        if stage != "authority" or rejected != 1:
            failure = "unexpected takeover"
            return
        stage = "cast"
        for other in members:
            if members[other] == 1:
                transmit(other,"go")
        return
    if data == "request_gm" and seat == 1:
        for other in members:
            if members[other] == 0:
                transmit(other,"take_now")
        return
    if data == "cast/9" and seat == 1 and stage == "cast":
        casts += 1
        var key := str(seat)+"/"+data
        if results.has(key):
            transmit(sender,"duplicate/"+str(results[key]))
            return
        # Known roll and damage isolate delivery from random number generation.
        var roll := 17
        var damage := 9 if Rules.attack(roll,1,7,16).hit else 0
        hp -= damage
        results[key] = "result/1/%s/7/16/%s/%s" % [roll,damage,hp]
        for other in members:
            transmit(other,results[key])
        return
    if data == "ack/"+MAGIC and not passed.has(sender):
        passed[sender] = true
        if passed.size() == N:
            finished = casts == 2 and hp == 35 and results.size() == 1 and rejected == 1
            if not finished:
                failure = "wrong counters"
        return
    failure = "unexpected client event"

func client_receive(data: String) -> void:
    if data.begins_with("seat/"):
        me = int(data.get_slice("/",1))
        if me != int(OS.get_environment("TB_CHECK_EXPECT")):
            failure = "seat mismatch"
        return
    if data == "act" and me == 1:
        transmit(peer,"take")
    elif data == "denied" and me == 1:
        denial_received = true
        transmit(peer,"request_gm")
    elif data == "take_now" and me == 0:
        transmit(peer,"take")
    elif data == "go" and me == 1 and denial_received:
        transmit(peer,"cast/9")
        transmit(peer,"cast/9")
    elif data == MAGIC and not event_received:
        event_received = true
    elif data == "duplicate/"+MAGIC and me == 1 and event_received:
        duplicate_confirmed = true
    else:
        failure = "unexpected host event"
    if event_received and (me != 1 or duplicate_confirmed):
        transmit(peer,"ack/"+MAGIC)
        # Give the packet a chance to leave before shutting down this process.
        wire.flush()
        finished = true
