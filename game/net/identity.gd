extends RefCounted
## Key, certificate and invitation codes of a dedicated server. They live in its data
## folder, outside the repository; the private key never leaves that machine.

const C := preload("res://core/config.gd")


static func _private(path: String) -> void:
	if OS.get_name() != "Windows":
		FileAccess.set_unix_permissions(path, FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER)


## Returns {"options": TLSOptions, "certificate": PEM text} or {} on failure.
static func certificate(directory: String) -> Dictionary:
	var key_path := directory.path_join("server.key")
	var cert_path := directory.path_join("server.crt")
	var key := CryptoKey.new()
	var cert := X509Certificate.new()
	if FileAccess.file_exists(key_path) and FileAccess.file_exists(cert_path):
		if key.load(key_path) != OK or cert.load(cert_path) != OK:
			return {}
	else:
		var crypto := Crypto.new()
		key = crypto.generate_rsa(2048)
		cert = crypto.generate_self_signed_certificate(key, "CN=%s,O=ThirdBell,C=XX" % C.TLS_NAME, "20260101000000", "20360101000000")
		if cert == null or key.save(key_path) != OK or cert.save(cert_path) != OK:
			return {}
		_private(key_path)
	return {"options": TLSOptions.server(key, cert), "certificate": FileAccess.get_file_as_string(cert_path)}


static func _fresh() -> Dictionary:
	var crypto := Crypto.new()
	return {"gm": crypto.generate_random_bytes(8).hex_encode(), "hero": crypto.generate_random_bytes(8).hex_encode()}


## The unencrypted LAN mode gets its own codes for one launch only: a code that has
## crossed a network in the clear must never open the protected server.
static func lan_codes() -> Dictionary:
	return _fresh()


## Codes of the protected server survive restarts until the administrator asks for new ones.
static func codes(directory: String, renew: bool) -> Dictionary:
	var path := directory.path_join("codes.json")
	if not renew and FileAccess.file_exists(path):
		var stored: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if stored is Dictionary and stored.get("gm") is String and stored.get("hero") is String:
			return stored
	var fresh := _fresh()
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return {}
	file.store_string(JSON.stringify(fresh))
	file.close()
	_private(path)
	return fresh
