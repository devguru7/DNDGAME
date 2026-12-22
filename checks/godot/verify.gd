extends SceneTree
const Rules = preload("res://rules.gd")
var errors: Array[String] = []
var count := 0

func expect(actual: Variant, wanted: Variant, label: String) -> void:
    count += 1
    if actual != wanted:
        errors.append("%s — got %s, expected %s" % [label, actual, wanted])

func _initialize() -> void:
    for mode in range(4):
        var hits := 0
        var crits := 0
        for a in range(1,21):
            for b in range(1,21):
                var result := Rules.attack(a,b,7,15,mode in [1,3], mode in [2,3])
                hits += int(result.hit)
                crits += int(result.crit)
        expect(hits, [260,351,169,260][mode], "hits %s" % mode)
        expect(crits, [20,39,1,20][mode], "crits %s" % mode)
    expect(Rules.attack(1,20,100,10).hit,false,"natural 1")
    expect(Rules.attack(20,1,-10,99).hit,true,"natural 20")
    expect(Rules.attack(8,1,7,15).hit,true,"equal AC")
    expect(Rules.attack(10,1,7,13,false,false,true).spend_shield,true,"save by 1")
    expect(Rules.attack(10,1,7,13,false,false,true).hit,false,"shield stops damage")
    expect(Rules.attack(11,1,7,13,false,false,true).spend_shield,false,"tie after shield")
    expect(Rules.attack(20,1,1,19,false,false,true).spend_shield,false,"crit bypasses shield")
    expect(Rules.attack(7,1,1,19,false,false,true).spend_shield,false,"miss saves slot")
    expect(Rules.check(1,15,16),true,"ordinary 1")
    expect(Rules.check(20,-1,20),false,"ordinary 20")
    for pair in [[0,0],[1,10],[19,10],[21,10],[25,12],[80,30]]:
        expect(Rules.concentration_dc(pair[0]),pair[1],"concentration %s" % pair[0])
    expect(Rules.final_damage(27,false,false),27,"blast no save")
    expect(Rules.final_damage(27,true,false),13,"blast save")
    expect(Rules.final_damage(27,true,true),6,"save and resistance")
    expect(Rules.verdict("",false,1,1,2699,false),"","before timeout")
    expect(Rules.verdict("",false,1,1,2700,false),"reef","deadline")
    expect(Rules.verdict("",false,2,1,2700,false),"mirrors","mirror on deadline")
    expect(Rules.verdict("",false,2,0,2700,true),"mirrors","tie")
    expect(Rules.verdict("",true,2,0,2700,true),"ruling","GM confirms in time")
    expect(Rules.verdict("",false,1,0,2700,true),"boss","boss at deadline")
    expect(Rules.verdict("",false,0,1,2450,true),"party","defeat")
    expect(Rules.verdict("reef",true,2,0,2701,true),"reef","final lock")
    if errors.is_empty():
        print("PASS rules checks=",count," d20_pairs=1600")
    else:
        for problem in errors:
            print("FAIL ",problem)
    quit(0 if errors.is_empty() else 1)
