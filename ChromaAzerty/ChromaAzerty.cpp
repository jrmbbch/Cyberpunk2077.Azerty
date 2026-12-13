// Remplace CChromaEditorLibrary64.dll de Cyberpunk 2077.
// Chaque fonction exportée est un relais (Relays.asm, généré par build.ps1) vers la
// bibliothèque d'origine, renommée CChromaEditorLibrary64Orig.dll, sauf
// PluginSetKeyColorAllFramesRGB, qui sert au jeu à allumer les touches de ses
// raccourcis : on y échange A<->Q et W<->Z pour un clavier AZERTY.
//
// Compilée sans bibliothèque C (point d'entrée DllMain, kernel32 uniquement).

#include "Exports.h" // kExportNames, kExportCount (générés)

typedef void* HMODULE;
typedef int BOOL;
typedef unsigned long DWORD;

extern "C"
{
    __declspec(dllimport) BOOL __stdcall GetModuleHandleExW(DWORD flags, const wchar_t* name, HMODULE* module);
    __declspec(dllimport) DWORD __stdcall GetModuleFileNameW(HMODULE module, wchar_t* path, DWORD size);
    __declspec(dllimport) HMODULE __stdcall LoadLibraryW(const wchar_t* path);
    __declspec(dllimport) void* __stdcall GetProcAddress(HMODULE module, const char* name);
    __declspec(dllimport) BOOL __stdcall DisableThreadLibraryCalls(HMODULE module);

    // Adresses des fonctions d'origine, lues par les relais ; nulles tant que non résolues.
    void* g_table[kExportCount];

    // Relais de repli quand l'originale est introuvable : renvoie 0 (défini dans Relays.asm).
    void __cdecl ReturnZero();
}

namespace
{
    constexpr DWORD FromAddress = 0x4;        // GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS
    constexpr DWORD UnchangedRefCount = 0x2;  // GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT
    constexpr DWORD MaxPath = 1024;

    // Codes Razer RZKEY : rangée dans l'octet haut, colonne dans l'octet bas.
    constexpr int RZKEY_Q = 0x0202;
    constexpr int RZKEY_W = 0x0203;
    constexpr int RZKEY_A = 0x0302;
    constexpr int RZKEY_Z = 0x0403;

    using SetKeyColorAllFramesRGB = void(__cdecl*)(int animationId, int rzkey, int red, int green, int blue);

    HMODULE g_original = nullptr;

    int SwapAzerty(int rzkey)
    {
        switch (rzkey)
        {
        case RZKEY_Q: return RZKEY_A;
        case RZKEY_A: return RZKEY_Q;
        case RZKEY_W: return RZKEY_Z;
        case RZKEY_Z: return RZKEY_W;
        default: return rzkey;
        }
    }

    // Charge la bibliothèque d'origine depuis le dossier de celle-ci (jamais via le chemin de recherche).
    HMODULE LoadOriginal()
    {
        if (g_original != nullptr)
        {
            return g_original;
        }

        HMODULE self = nullptr;
        if (!GetModuleHandleExW(FromAddress | UnchangedRefCount, reinterpret_cast<const wchar_t*>(&LoadOriginal), &self))
        {
            return nullptr;
        }

        static const wchar_t fileName[] = L"CChromaEditorLibrary64Orig.dll";
        wchar_t path[MaxPath];
        DWORD length = GetModuleFileNameW(self, path, MaxPath);
        if (length == 0 || length >= MaxPath)
        {
            return nullptr;
        }

        DWORD dir = length;
        while (dir > 0 && path[dir - 1] != L'\\')
        {
            --dir;
        }
        if (dir == 0 || dir + sizeof(fileName) / sizeof(wchar_t) > MaxPath)
        {
            return nullptr;
        }
        for (volatile DWORD i = 0; i < sizeof(fileName) / sizeof(wchar_t); ++i)
        {
            path[dir + i] = fileName[i];
        }

        g_original = LoadLibraryW(path);
        return g_original;
    }
}

// Appelée par les relais au premier appel : remplit g_table (repli sur ReturnZero).
extern "C" void __cdecl ResolveAll()
{
    HMODULE original = LoadOriginal();
    for (unsigned i = 0; i < kExportCount; ++i)
    {
        void* target = original != nullptr ? GetProcAddress(original, kExportNames[i]) : nullptr;
        g_table[i] = target != nullptr ? target : reinterpret_cast<void*>(&ReturnZero);
    }
}

extern "C" void __cdecl ProxySetKeyColorAllFramesRGB(int animationId, int rzkey, int red, int green, int blue)
{
    if (g_table[kSetKeyColorAllFramesRGBIndex] == nullptr)
    {
        ResolveAll();
    }
    void* target = g_table[kSetKeyColorAllFramesRGBIndex];
    if (target == reinterpret_cast<void*>(&ReturnZero))
    {
        return;
    }
    reinterpret_cast<SetKeyColorAllFramesRGB>(target)(animationId, SwapAzerty(rzkey), red, green, blue);
}

extern "C" BOOL __stdcall DllMain(HMODULE module, DWORD reason, void*)
{
    if (reason == 1) // DLL_PROCESS_ATTACH
    {
        DisableThreadLibraryCalls(module);
    }
    return 1;
}
