// A thin bridge between Godot and the Vosk speech recogniser (Apache 2.0).
// It has no hard dependency: libvosk is opened by path when the player turns the
// microphone on, so a missing or broken library is an ordinary error text.
// Built by tools/voice/build.py. Every method takes and returns plain strings; the
// recogniser must be used by one thread at a time (view/voice_engine.gd owns it).
#include "gdextension_interface.h"

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <string>
#include <vector>

#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#define EXPORT extern "C" __declspec(dllexport)
#else
#include <dlfcn.h>
#define EXPORT extern "C" __attribute__((visibility("default")))
#endif

namespace {

// --- Godot -------------------------------------------------------------------

GDExtensionClassLibraryPtr library;
GDExtensionInterfaceStringNewWithUtf8CharsAndLen string_new;
GDExtensionInterfaceStringToUtf8Chars string_read;
GDExtensionInterfaceStringNameNewWithUtf8Chars name_new;
GDExtensionInterfaceVariantGetType variant_type;
GDExtensionInterfacePackedByteArrayOperatorIndexConst bytes_at;
GDExtensionInterfaceClassdbConstructObject construct;
GDExtensionInterfaceObjectSetInstance set_instance;
GDExtensionVariantFromTypeConstructorFunc variant_from_string;
GDExtensionTypeFromVariantConstructorFunc string_from_variant, bytes_from_variant, int_from_variant, float_from_variant;
GDExtensionPtrBuiltInMethod size_method;
GDExtensionPtrDestructor string_free, name_free, bytes_free;

// Opaque Godot values. The real ones are 8 (String, StringName) and 16 bytes (PackedByteArray).
struct Opaque {
	alignas(8) unsigned char data[32] = {};
};

struct Name : Opaque {
	explicit Name(const char *text) { name_new(data, text); }
	~Name() { name_free(data); }
	Name(const Name &) = delete;
};

std::string to_text(GDExtensionConstVariantPtr value) {
	if (variant_type(value) != GDEXTENSION_VARIANT_TYPE_STRING)
		return "";
	Opaque text;
	string_from_variant(text.data, const_cast<void *>(value));
	std::string out(static_cast<size_t>(string_read(text.data, nullptr, 0)), '\0');
	string_read(text.data, out.data(), static_cast<GDExtensionInt>(out.size()));
	string_free(text.data);
	return out;
}

double to_number(GDExtensionConstVariantPtr value) {
	if (variant_type(value) == GDEXTENSION_VARIANT_TYPE_INT) {
		int64_t n = 0;
		int_from_variant(&n, const_cast<void *>(value));
		return static_cast<double>(n);
	}
	double n = 0;
	if (variant_type(value) == GDEXTENSION_VARIANT_TYPE_FLOAT)
		float_from_variant(&n, const_cast<void *>(value));
	return n;
}

int64_t bytes_size(Opaque &bytes) {
	int64_t size = 0;
	size_method(bytes.data, nullptr, &size, 0);
	return size;
}

// --- Vosk --------------------------------------------------------------------

struct Vosk {
	void *(*model_new)(const char *) = nullptr;
	void (*model_free)(void *) = nullptr;
	int (*find_word)(void *, const char *) = nullptr;
	void *(*recognizer_new)(void *, float) = nullptr;
	void *(*recognizer_new_grm)(void *, float, const char *) = nullptr;
	void (*set_words)(void *, int) = nullptr;
	int (*accept)(void *, const char *, int) = nullptr;
	const char *(*result)(void *) = nullptr;
	const char *(*partial)(void *) = nullptr;
	const char *(*final_result)(void *) = nullptr;
	void (*reset)(void *) = nullptr;
	void (*recognizer_free)(void *) = nullptr;
	void (*log_level)(int) = nullptr;
	bool ready = false;
} vosk;

#ifdef _WIN32
std::wstring wide(const std::string &text) {
	int n = MultiByteToWideChar(CP_UTF8, 0, text.data(), static_cast<int>(text.size()), nullptr, 0);
	std::wstring out(static_cast<size_t>(n), L'\0');
	MultiByteToWideChar(CP_UTF8, 0, text.data(), static_cast<int>(text.size()), out.data(), n);
	for (wchar_t &c : out)
		if (c == L'/')
			c = L'\\';
	return out;
}

// Kaldi opens files by narrow names in the system code page. Returns "" when a path has no such name.
std::string narrow(const std::wstring &text) {
	BOOL lost = FALSE;
	const bool utf8 = GetACP() == CP_UTF8;
	int n = WideCharToMultiByte(CP_ACP, 0, text.data(), static_cast<int>(text.size()), nullptr, 0, nullptr, utf8 ? nullptr : &lost);
	std::string out(static_cast<size_t>(n), '\0');
	WideCharToMultiByte(CP_ACP, 0, text.data(), static_cast<int>(text.size()), out.data(), n, nullptr, utf8 ? nullptr : &lost);
	if (lost)
		return "";
	std::vector<wchar_t> back(text.size() + 1); // best-fit letters are not reported as lost
	int m = MultiByteToWideChar(CP_ACP, 0, out.data(), n, back.data(), static_cast<int>(back.size()));
	return std::wstring(back.data(), static_cast<size_t>(m)) == text ? out : "";
}

void *open_library(const std::string &path, std::string &error) {
	// The altered search path finds the compiler runtime lying next to libvosk.
	HMODULE module = LoadLibraryExW(wide(path).c_str(), nullptr, LOAD_WITH_ALTERED_SEARCH_PATH);
	if (module == nullptr)
		error = "library error " + std::to_string(GetLastError());
	return reinterpret_cast<void *>(module);
}

void *symbol(void *module, const char *name) {
	return reinterpret_cast<void *>(GetProcAddress(reinterpret_cast<HMODULE>(module), name));
}

void *open_model(const std::string &path) {
	const std::wstring full = wide(path);
	std::string plain = narrow(full);
	if (plain.empty()) { // letters outside the code page: the short 8.3 name, if the disk has one
		std::vector<wchar_t> small(MAX_PATH * 4);
		DWORD n = GetShortPathNameW(full.c_str(), small.data(), static_cast<DWORD>(small.size()));
		if (n > 0 && n < small.size())
			plain = narrow(std::wstring(small.data(), n));
	}
	if (!plain.empty())
		return vosk.model_new(plain.c_str());
	// The last resort: load it as the current folder and go back.
	std::vector<wchar_t> before(32768);
	GetCurrentDirectoryW(static_cast<DWORD>(before.size()), before.data());
	if (!SetCurrentDirectoryW(full.c_str()))
		return nullptr;
	void *model = vosk.model_new(".");
	SetCurrentDirectoryW(before.data());
	return model;
}
#else
void *open_library(const std::string &path, std::string &error) {
	void *module = dlopen(path.c_str(), RTLD_NOW | RTLD_LOCAL);
	if (module == nullptr)
		error = dlerror();
	return module;
}

void *symbol(void *module, const char *name) { return dlsym(module, name); }

void *open_model(const std::string &path) { return vosk.model_new(path.c_str()); }
#endif

template <typename F>
bool take(void *module, const char *name, F &slot) {
	slot = reinterpret_cast<F>(symbol(module, name));
	return slot != nullptr;
}

std::string load_vosk(const std::string &path) {
	if (vosk.ready)
		return "";
	std::string error;
	void *module = open_library(path, error);
	if (module == nullptr)
		return error;
	if (!(take(module, "vosk_model_new", vosk.model_new) && take(module, "vosk_model_free", vosk.model_free) &&
				take(module, "vosk_model_find_word", vosk.find_word) && take(module, "vosk_recognizer_new", vosk.recognizer_new) &&
				take(module, "vosk_recognizer_new_grm", vosk.recognizer_new_grm) && take(module, "vosk_recognizer_set_words", vosk.set_words) &&
				take(module, "vosk_recognizer_accept_waveform", vosk.accept) && take(module, "vosk_recognizer_result", vosk.result) &&
				take(module, "vosk_recognizer_partial_result", vosk.partial) && take(module, "vosk_recognizer_final_result", vosk.final_result) &&
				take(module, "vosk_recognizer_reset", vosk.reset) && take(module, "vosk_recognizer_free", vosk.recognizer_free) &&
				take(module, "vosk_set_log_level", vosk.log_level)))
		return "library has no recogniser";
	vosk.log_level(-1);
	vosk.ready = true;
	return "";
}

// --- the class ---------------------------------------------------------------

// Two recognisers hear the same sound: one knows only the formulas and a few common words,
// the other the whole vocabulary. The game compares them to refuse ordinary speech.
struct Engine {
	void *model = nullptr;
	void *formulas = nullptr;
	void *open_speech = nullptr;
	std::string heard[2]; // finished pieces, comma-separated JSON objects
	std::vector<int16_t> mono;

	void drop_recognisers() {
		if (formulas != nullptr)
			vosk.recognizer_free(formulas);
		if (open_speech != nullptr)
			vosk.recognizer_free(open_speech);
		formulas = open_speech = nullptr;
		heard[0].clear();
		heard[1].clear();
	}

	~Engine() {
		drop_recognisers();
		if (model != nullptr)
			vosk.model_free(model);
	}

	void keep(int which, const char *json) {
		if (std::strstr(json, "\"text\" : \"\"") != nullptr)
			return; // silence
		if (!heard[which].empty())
			heard[which] += ',';
		heard[which] += json;
	}

	std::string open(const std::string &lib, const std::string &folder) {
		if (model != nullptr)
			return "";
		std::string error = load_vosk(lib);
		if (!error.empty())
			return error;
		model = open_model(folder);
		return model == nullptr ? "model did not open" : "";
	}

	std::string configure(const std::string &grammar, float rate) {
		if (model == nullptr)
			return "no model";
		drop_recognisers();
		formulas = vosk.recognizer_new_grm(model, rate, grammar.c_str());
		open_speech = vosk.recognizer_new(model, rate);
		if (formulas == nullptr || open_speech == nullptr) {
			drop_recognisers();
			return "no recogniser";
		}
		vosk.set_words(formulas, 1);
		vosk.set_words(open_speech, 1);
		return "";
	}

	// Stereo frames of 32-bit floats, as Godot hands them out. Returns "<peak> <1 when the phrase ended>".
	std::string feed(const uint8_t *data, size_t size, float gain) {
		const size_t frames = size / (2 * sizeof(float));
		if (formulas == nullptr || frames == 0)
			return "0 0";
		mono.resize(frames);
		float peak = 0.0f;
		for (size_t i = 0; i < frames; i++) {
			float pair[2];
			std::memcpy(pair, data + i * sizeof(pair), sizeof(pair));
			float value = (pair[0] + pair[1]) * 0.5f * gain;
			if (value != value) // a broken driver
				value = 0.0f;
			value = std::min(1.0f, std::max(-1.0f, value));
			peak = std::max(peak, std::fabs(value));
			mono[i] = static_cast<int16_t>(value * 32767.0f);
		}
		const char *bytes = reinterpret_cast<const char *>(mono.data());
		const int length = static_cast<int>(frames * sizeof(int16_t));
		if (vosk.accept(formulas, bytes, length) == 1)
			keep(0, vosk.result(formulas));
		if (vosk.accept(open_speech, bytes, length) == 1)
			keep(1, vosk.result(open_speech));
		char out[32];
		std::snprintf(out, sizeof(out), "%d %d", static_cast<int>(peak * 1000.0f), heard[0].empty() ? 0 : 1);
		return out;
	}

	std::string partial() { return formulas == nullptr ? "" : std::string("[") + (heard[0].empty() ? "" : heard[0] + ",") + vosk.partial(formulas) + "]"; }

	std::string finish() {
		if (formulas == nullptr)
			return "";
		keep(0, vosk.final_result(formulas));
		keep(1, vosk.final_result(open_speech));
		std::string out = "{\"formula\":[" + heard[0] + "],\"speech\":[" + heard[1] + "]}";
		reset();
		return out;
	}

	std::string reset() {
		if (formulas != nullptr) {
			vosk.reset(formulas);
			vosk.reset(open_speech);
		}
		heard[0].clear();
		heard[1].clear();
		return "";
	}
};

enum Method { OPEN, CONFIGURE, FEED, PARTIAL, FINISH, RESET, KNOWS };

struct Entry {
	const char *name;
	Method method;
	int arguments;
};
constexpr Entry METHODS[] = { { "open", OPEN, 2 }, { "configure", CONFIGURE, 2 }, { "feed", FEED, 2 }, { "partial", PARTIAL, 0 },
	{ "finish", FINISH, 0 }, { "reset", RESET, 0 }, { "knows", KNOWS, 1 } };

void call(void *method, GDExtensionClassInstancePtr instance, const GDExtensionConstVariantPtr *args, GDExtensionInt count,
		GDExtensionVariantPtr r_return, GDExtensionCallError *r_error) {
	const Entry &entry = *static_cast<const Entry *>(method);
	Engine &engine = *static_cast<Engine *>(instance);
	if (count != entry.arguments) {
		r_error->error = count < entry.arguments ? GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS : GDEXTENSION_CALL_ERROR_TOO_MANY_ARGUMENTS;
		r_error->expected = entry.arguments;
		return;
	}
	std::string out;
	switch (entry.method) {
		case OPEN:
			out = engine.open(to_text(args[0]), to_text(args[1]));
			break;
		case CONFIGURE:
			out = engine.configure(to_text(args[0]), static_cast<float>(to_number(args[1])));
			break;
		case FEED:
			if (variant_type(args[0]) == GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY) {
				Opaque bytes;
				bytes_from_variant(bytes.data, const_cast<void *>(args[0]));
				const int64_t size = bytes_size(bytes);
				if (size > 0)
					out = engine.feed(bytes_at(bytes.data, 0), static_cast<size_t>(size), static_cast<float>(to_number(args[1])));
				bytes_free(bytes.data);
			}
			break;
		case PARTIAL:
			out = engine.partial();
			break;
		case FINISH:
			out = engine.finish();
			break;
		case RESET:
			out = engine.reset();
			break;
		case KNOWS:
			out = engine.model != nullptr && vosk.find_word(engine.model, to_text(args[0]).c_str()) >= 0 ? "yes" : "";
			break;
	}
	Opaque text;
	string_new(text.data, out.data(), static_cast<GDExtensionInt>(out.size()));
	variant_from_string(r_return, text.data);
	string_free(text.data);
	r_error->error = GDEXTENSION_CALL_OK;
}

GDExtensionObjectPtr create(void *, GDExtensionBool) {
	Name parent("RefCounted"), self("ThirdBellVoice");
	GDExtensionObjectPtr object = construct(parent.data);
	set_instance(object, self.data, new Engine());
	return object;
}

void destroy(void *, GDExtensionClassInstancePtr instance) { delete static_cast<Engine *>(instance); }

void initialize(void *, GDExtensionInitializationLevel level);

template <typename F>
void get(GDExtensionInterfaceGetProcAddress find, const char *name, F &slot) { slot = reinterpret_cast<F>(find(name)); }

GDExtensionInterfaceClassdbRegisterExtensionClass4 register_class;
GDExtensionInterfaceClassdbRegisterExtensionClassMethod register_method;
GDExtensionInterfaceClassdbUnregisterExtensionClass unregister_class;

void initialize(void *, GDExtensionInitializationLevel level) {
	if (level != GDEXTENSION_INITIALIZATION_SCENE)
		return;
	Name self("ThirdBellVoice"), parent("RefCounted"), none("");
	Opaque empty;
	string_new(empty.data, "", 0);
	GDExtensionClassCreationInfo4 info = {};
	info.is_exposed = true;
	info.create_instance_func = create;
	info.free_instance_func = destroy;
	register_class(library, self.data, parent.data, &info);
	for (const Entry &entry : METHODS) {
		Name method(entry.name);
		GDExtensionPropertyInfo value = { GDEXTENSION_VARIANT_TYPE_STRING, none.data, none.data, 0, empty.data, 6 };
		GDExtensionPropertyInfo argument = { GDEXTENSION_VARIANT_TYPE_NIL, none.data, none.data, 0, empty.data, 6 | (1 << 17) };
		std::vector<GDExtensionPropertyInfo> arguments(static_cast<size_t>(entry.arguments), argument);
		std::vector<GDExtensionClassMethodArgumentMetadata> metadata(static_cast<size_t>(entry.arguments), GDEXTENSION_METHOD_ARGUMENT_METADATA_NONE);
		GDExtensionClassMethodInfo m = {};
		m.name = method.data;
		m.method_userdata = const_cast<Entry *>(&entry);
		m.call_func = call;
		m.method_flags = GDEXTENSION_METHOD_FLAGS_DEFAULT;
		m.has_return_value = true;
		m.return_value_info = &value;
		m.argument_count = static_cast<uint32_t>(entry.arguments);
		m.arguments_info = arguments.data();
		m.arguments_metadata = metadata.data();
		register_method(library, self.data, &m);
	}
	string_free(empty.data);
}

void deinitialize(void *, GDExtensionInitializationLevel level) {
	if (level == GDEXTENSION_INITIALIZATION_SCENE)
		unregister_class(library, Name("ThirdBellVoice").data);
}

} // namespace

EXPORT GDExtensionBool thirdbell_voice_init(GDExtensionInterfaceGetProcAddress find, GDExtensionClassLibraryPtr lib, GDExtensionInitialization *out) {
	library = lib;
	GDExtensionInterfaceVariantGetPtrDestructor destructor;
	GDExtensionInterfaceGetVariantFromTypeConstructor from_type;
	GDExtensionInterfaceGetVariantToTypeConstructor to_type;
	get(find, "string_new_with_utf8_chars_and_len", string_new);
	get(find, "string_to_utf8_chars", string_read);
	get(find, "string_name_new_with_utf8_chars", name_new);
	get(find, "variant_get_type", variant_type);
	get(find, "packed_byte_array_operator_index_const", bytes_at);
	get(find, "classdb_construct_object", construct);
	get(find, "object_set_instance", set_instance);
	get(find, "variant_get_ptr_destructor", destructor);
	get(find, "get_variant_from_type_constructor", from_type);
	get(find, "get_variant_to_type_constructor", to_type);
	get(find, "classdb_register_extension_class4", register_class);
	get(find, "classdb_register_extension_class_method", register_method);
	get(find, "classdb_unregister_extension_class", unregister_class);
	if (!string_new || !string_read || !name_new || !variant_type || !bytes_at || !construct || !set_instance || !destructor || !from_type ||
			!to_type || !register_class || !register_method || !unregister_class)
		return false; // another engine version: the game goes on without a microphone
	name_free = destructor(GDEXTENSION_VARIANT_TYPE_STRING_NAME);
	GDExtensionInterfaceVariantGetPtrBuiltinMethod builtin;
	get(find, "variant_get_ptr_builtin_method", builtin);
	if (builtin == nullptr)
		return false;
	Name size("size");
	size_method = builtin(GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY, size.data, 3173160232);
	if (size_method == nullptr)
		return false;
	string_free = destructor(GDEXTENSION_VARIANT_TYPE_STRING);
	bytes_free = destructor(GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY);
	variant_from_string = from_type(GDEXTENSION_VARIANT_TYPE_STRING);
	string_from_variant = to_type(GDEXTENSION_VARIANT_TYPE_STRING);
	bytes_from_variant = to_type(GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY);
	int_from_variant = to_type(GDEXTENSION_VARIANT_TYPE_INT);
	float_from_variant = to_type(GDEXTENSION_VARIANT_TYPE_FLOAT);
	out->minimum_initialization_level = GDEXTENSION_INITIALIZATION_SCENE;
	out->initialize = initialize;
	out->deinitialize = deinitialize;
	return true;
}
