// Dawn asks for the id of a ComPtr<ID3D12Device>. Microsoft's compiler answers with the id of the interface inside;
// MinGW's __uuidof leaves the question to the linker, and this answers it.
#include <d3d12.h>
#include <wrl/client.h>

template <>
const GUID &__mingw_uuidof<Microsoft::WRL::ComPtr<ID3D12Device>>() {
    return __uuidof(ID3D12Device);
}
