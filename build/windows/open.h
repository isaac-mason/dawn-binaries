// Given to Dawn's DynamicLib.cpp alone, which opens every library Dawn uses: these answer for the ones inside the program.
#pragma once
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
extern "C" HMODULE openLibrary(const char *name, HANDLE file, DWORD flags);
extern "C" FARPROC findInLibrary(HMODULE library, const char *name);
extern "C" BOOL closeLibrary(HMODULE library);
#define LoadLibraryExA openLibrary
#define GetProcAddress findInLibrary
#define FreeLibrary closeLibrary
