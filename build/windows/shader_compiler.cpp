#include <windows.h>
#include <string.h>

// Microsoft's shader compiler sets itself up in DllMain, which a program never calls. The build renames that function,
// and the first use calls it once. It stays set up until the process ends.
extern "C++" BOOL WINAPI ShaderCompilerMain(HINSTANCE, DWORD, LPVOID);
extern "C" HRESULT __stdcall DxcCreateInstance(REFCLSID, REFIID, LPVOID *);
// A reader of debug files for Microsoft's debugger, which only Microsoft's compiler can build.
extern "C++" HRESULT CreateDxcDiaDataSource(REFIID, LPVOID *) { return E_NOTIMPL; }

// Its address stands for the library.
static char inside;

extern "C" HMODULE openLibrary(const char *name, HANDLE file, DWORD flags) {
  const char *last = name;
  for (const char *at = name; *at; at++)
    if (*at == '/' || *at == '\\') last = at + 1;
  if (strcmp(last, "dxcompiler.dll") != 0) return LoadLibraryExA(name, file, flags);
  static const BOOL ready = ShaderCompilerMain(nullptr, DLL_PROCESS_ATTACH, nullptr);
  if (!ready) SetLastError(ERROR_DLL_INIT_FAILED);
  return ready ? reinterpret_cast<HMODULE>(&inside) : nullptr;
}

extern "C" FARPROC findInLibrary(HMODULE library, const char *name) {
  if (library != reinterpret_cast<HMODULE>(&inside)) return GetProcAddress(library, name);
  if (strcmp(name, "DxcCreateInstance") == 0) return reinterpret_cast<FARPROC>(&DxcCreateInstance);
  SetLastError(ERROR_PROC_NOT_FOUND);
  return nullptr;
}

extern "C" BOOL closeLibrary(HMODULE library) {
  return library == reinterpret_cast<HMODULE>(&inside) ? TRUE : FreeLibrary(library);
}
