extends RefCounted
## One pasteable line: address, port, role code and, in protected mode, the server's certificate.

const PREFIX := "TB1:"


static func encode(address: String, port: int, code: String, certificate: String = "") -> String:
	var data := {"a": address, "p": port, "c": code}
	if certificate != "":
		data["t"] = certificate
	return PREFIX + Marshalls.utf8_to_base64(JSON.stringify(data))


## Returns {} for anything that is not a well-formed invitation.
static func decode(text: String) -> Dictionary:
	var compact := ""
	for i in text.length():
		if text.unicode_at(i) > 32: # messengers like to wrap long lines
			compact += text[i]
	if not compact.begins_with(PREFIX) or compact.length() > 8000:
		return {}
	var body := compact.substr(PREFIX.length())
	var shape := RegEx.create_from_string("^[A-Za-z0-9+/]+={0,2}$")
	if body.length() % 4 != 0 or shape.search(body) == null:
		return {}
	var json := JSON.new()
	if json.parse(Marshalls.base64_to_utf8(body)) != OK or not json.data is Dictionary:
		return {}
	var data: Dictionary = json.data
	if not data.get("a") is String or not data.get("p") is float or not data.get("c") is String:
		return {}
	var port := int(data["p"])
	if port < 1 or port > 65535 or str(data["a"]).is_empty():
		return {}
	var result := {"address": str(data["a"]), "port": port, "code": str(data["c"]), "certificate": ""}
	if data.has("t"):
		if not data["t"] is String or not str(data["t"]).begins_with("-----BEGIN CERTIFICATE-----"):
			return {}
		result["certificate"] = str(data["t"])
	return result


## Trust exactly this certificate and require the server's fixed name.
static func client_options(certificate: String, expected_name: String) -> TLSOptions:
	var trusted := X509Certificate.new()
	if trusted.load_from_string(certificate) != OK:
		return null
	return TLSOptions.client(trusted, expected_name)
