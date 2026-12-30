// What Dawn uses of the Windows SDK's header of this name, which MinGW lacks: the interface a graphics capture tool
// answers to. Can go when MinGW has it.
#pragma once
#include <unknwn.h>

struct IDXGraphicsAnalysis : IUnknown {
    virtual void STDMETHODCALLTYPE BeginCapture() = 0;
    virtual void STDMETHODCALLTYPE EndCapture() = 0;
};
__CRT_UUID_DECL(IDXGraphicsAnalysis, 0x9f251514, 0x9d4d, 0x4902, 0x9d, 0x60, 0x18, 0x98, 0x8a, 0xb7, 0xd4, 0xb5)
