// Draws off screen with nothing but webgpu.h, and reads the pixels back: a triangle, and a compute shader that uses
// 16-bit floats and subgroups where the adapter has them, which only the newer shader compiler can build.
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#ifdef _WIN32
#include <windows.h>
#undef TEXT
#endif
#include "webgpu.h"

static WGPUInstance instance;
static int errors;
#define TEXT(t) ((WGPUStringView){t, WGPU_STRLEN})
static void waitFor(WGPUFuture future) {
    WGPUFutureWaitInfo info = {future, 0};
    if (wgpuInstanceWaitAny(instance, 1, &info, UINT64_MAX) != WGPUWaitStatus_Success) { printf("wait failed\n"); exit(1); }
}
static void say(const char *what, WGPUStringView text) {
    printf("%s: %.*s\n", what, (int)(text.length == WGPU_STRLEN ? strlen(text.data) : text.length), text.data ? text.data : "");
    fflush(stdout);
}
static void gotAdapter(WGPURequestAdapterStatus s, WGPUAdapter a, WGPUStringView m, void *out, void *b) { if (!a) say("no adapter", m); *(WGPUAdapter *)out = a; }
static void gotDevice(WGPURequestDeviceStatus s, WGPUDevice d, WGPUStringView m, void *out, void *b) { if (!d) say("no device", m); *(WGPUDevice *)out = d; }
static void failed(WGPUDevice const *d, WGPUErrorType t, WGPUStringView m, void *a, void *b) { errors++; say("error", m); }
static void mapped(WGPUMapAsyncStatus s, WGPUStringView m, void *a, void *b) { if (s != WGPUMapAsyncStatus_Success) { errors++; say("map", m); } }
static WGPUShaderModule shader(WGPUDevice device, const char *text) {
    WGPUShaderSourceWGSL source = {.chain = {.sType = WGPUSType_ShaderSourceWGSL}, .code = TEXT(text)};
    WGPUShaderModuleDescriptor d = {.nextInChain = &source.chain};
    return wgpuDeviceCreateShaderModule(device, &d);
}
static const void *read(WGPUBuffer buffer, size_t size) {
    waitFor(wgpuBufferMapAsync(buffer, WGPUMapMode_Read, 0, size, (WGPUBufferMapCallbackInfo){.mode = WGPUCallbackMode_WaitAnyOnly, .callback = mapped}));
    return wgpuBufferGetConstMappedRange(buffer, 0, size);
}

int main(void) {
    WGPUInstanceFeatureName waits = WGPUInstanceFeatureName_TimedWaitAny;
    instance = wgpuCreateInstance(&(WGPUInstanceDescriptor){.requiredFeatureCount = 1, .requiredFeatures = &waits});
    WGPUAdapter adapter = NULL;
    WGPURequestAdapterOptions options = {.featureLevel = WGPUFeatureLevel_Core};
    waitFor(wgpuInstanceRequestAdapter(instance, &options, (WGPURequestAdapterCallbackInfo){.mode = WGPUCallbackMode_WaitAnyOnly, .callback = gotAdapter, .userdata1 = &adapter}));
    if (!adapter) return 1;
    WGPUAdapterInfo info = WGPU_ADAPTER_INFO_INIT;
    wgpuAdapterGetInfo(adapter, &info);
    say("adapter", info.device); say("driver", info.description);
    printf("backend: %d\n", info.backendType);
    WGPUFeatureName wanted[2]; size_t have = 0;
    if (wgpuAdapterHasFeature(adapter, WGPUFeatureName_ShaderF16)) wanted[have++] = WGPUFeatureName_ShaderF16;
    int half = have == 1;
    int groups = wgpuAdapterHasFeature(adapter, WGPUFeatureName_Subgroups);
    if (groups) wanted[have++] = WGPUFeatureName_Subgroups;
    WGPUDevice device = NULL;
    WGPUDeviceDescriptor dd = {.requiredFeatureCount = have, .requiredFeatures = wanted, .uncapturedErrorCallbackInfo = {.callback = failed}};
    waitFor(wgpuAdapterRequestDevice(adapter, &dd, (WGPURequestDeviceCallbackInfo){.mode = WGPUCallbackMode_WaitAnyOnly, .callback = gotDevice, .userdata1 = &device}));
    if (!device) return 1;
    WGPUQueue queue = wgpuDeviceGetQueue(device);

    WGPUShaderModule triangle = shader(device,
        "@vertex fn v(@builtin(vertex_index) i: u32) -> @builtin(position) vec4f { var p = array(vec2f(0, 0.8), vec2f(-0.8, -0.8), vec2f(0.8, -0.8)); return vec4f(p[i], 0, 1); }\n"
        "@fragment fn f() -> @location(0) vec4f { return vec4f(1, 0.5, 0, 1); }");
    WGPUColorTargetState target = {.format = WGPUTextureFormat_RGBA8Unorm, .writeMask = WGPUColorWriteMask_All};
    WGPUFragmentState fragment = {.module = triangle, .entryPoint = TEXT("f"), .targetCount = 1, .targets = &target};
    WGPURenderPipeline pipeline = wgpuDeviceCreateRenderPipeline(device, &(WGPURenderPipelineDescriptor){
        .vertex = {.module = triangle, .entryPoint = TEXT("v")}, .primitive = {.topology = WGPUPrimitiveTopology_TriangleList},
        .multisample = {.count = 1, .mask = ~0u}, .fragment = &fragment});
    WGPUTexture texture = wgpuDeviceCreateTexture(device, &(WGPUTextureDescriptor){.usage = WGPUTextureUsage_RenderAttachment | WGPUTextureUsage_CopySrc,
        .dimension = WGPUTextureDimension_2D, .size = {64, 64, 1}, .format = WGPUTextureFormat_RGBA8Unorm, .mipLevelCount = 1, .sampleCount = 1});
    WGPUBuffer pixels = wgpuDeviceCreateBuffer(device, &(WGPUBufferDescriptor){.usage = WGPUBufferUsage_CopyDst | WGPUBufferUsage_MapRead, .size = 64 * 256});
    WGPUCommandEncoder encoder = wgpuDeviceCreateCommandEncoder(device, NULL);
    WGPURenderPassColorAttachment color = {.view = wgpuTextureCreateView(texture, NULL), .depthSlice = WGPU_DEPTH_SLICE_UNDEFINED,
        .loadOp = WGPULoadOp_Clear, .storeOp = WGPUStoreOp_Store, .clearValue = {0, 0, 1, 1}};
    WGPURenderPassEncoder pass = wgpuCommandEncoderBeginRenderPass(encoder, &(WGPURenderPassDescriptor){.colorAttachmentCount = 1, .colorAttachments = &color});
    wgpuRenderPassEncoderSetPipeline(pass, pipeline);
    wgpuRenderPassEncoderDraw(pass, 3, 1, 0, 0);
    wgpuRenderPassEncoderEnd(pass);
    wgpuCommandEncoderCopyTextureToBuffer(encoder, &(WGPUTexelCopyTextureInfo){.texture = texture, .aspect = WGPUTextureAspect_All},
        &(WGPUTexelCopyBufferInfo){.buffer = pixels, .layout = {.bytesPerRow = 256, .rowsPerImage = 64}}, &(WGPUExtent3D){64, 64, 1});

    char text[1024];
    snprintf(text, sizeof text, "%s%s@group(0) @binding(0) var<storage, read_write> o: array<u32, 64>;\n"
        "@compute @workgroup_size(64) fn main(@builtin(global_invocation_id) i: vec3u) { let a = %s; let b = %s; o[i.x] = u32(a) + b; }",
        half ? "enable f16;\n" : "", groups ? "enable subgroups;\n" : "", half ? "f16(i.x) * 2.0h" : "f32(i.x) * 2.0", groups ? "min(subgroupAdd(1u), 1u)" : "1u");
    WGPUComputePipeline compute = wgpuDeviceCreateComputePipeline(device, &(WGPUComputePipelineDescriptor){.compute = {.module = shader(device, text), .entryPoint = TEXT("main")}});
    WGPUBuffer storage = wgpuDeviceCreateBuffer(device, &(WGPUBufferDescriptor){.usage = WGPUBufferUsage_Storage | WGPUBufferUsage_CopySrc, .size = 256});
    WGPUBuffer numbers = wgpuDeviceCreateBuffer(device, &(WGPUBufferDescriptor){.usage = WGPUBufferUsage_CopyDst | WGPUBufferUsage_MapRead, .size = 256});
    WGPUBindGroupEntry entry = {.binding = 0, .buffer = storage, .size = 256};
    WGPUBindGroup group = wgpuDeviceCreateBindGroup(device, &(WGPUBindGroupDescriptor){.layout = wgpuComputePipelineGetBindGroupLayout(compute, 0), .entryCount = 1, .entries = &entry});
    WGPUComputePassEncoder work = wgpuCommandEncoderBeginComputePass(encoder, NULL);
    wgpuComputePassEncoderSetPipeline(work, compute);
    wgpuComputePassEncoderSetBindGroup(work, 0, group, 0, NULL);
    wgpuComputePassEncoderDispatchWorkgroups(work, 1, 1, 1);
    wgpuComputePassEncoderEnd(work);
    wgpuCommandEncoderCopyBufferToBuffer(encoder, storage, 0, numbers, 0, 256);
    WGPUCommandBuffer commands = wgpuCommandEncoderFinish(encoder, NULL);
    wgpuQueueSubmit(queue, 1, &commands);

    const uint8_t *p = read(pixels, 64 * 256);
    const uint32_t *n = read(numbers, 256);
    if (!p || !n) return 1;
    const uint8_t *middle = p + 36 * 256 + 32 * 4;
    int inside = 0, wrong = 0;
    for (int y = 0; y < 64; y++) for (int x = 0; x < 64; x++) inside += p[y * 256 + x * 4] == 255;
    for (uint32_t i = 0; i < 64; i++) wrong += n[i] != i * 2 + 1;
    printf("middle %d,%d,%d corner %d,%d,%d, %d pixels drawn\n", middle[0], middle[1], middle[2], p[0], p[1], p[2], inside);
    printf("compute with 16-bit floats: %s, subgroups: %s, wrong numbers: %d\n", half ? "yes" : "no", groups ? "yes" : "no", wrong);
#ifdef _WIN32
    printf("dxcompiler.dll loaded: %s\n", GetModuleHandleA("dxcompiler.dll") ? "yes" : "no");
#endif
    int ok = !errors && !wrong && middle[0] == 255 && middle[1] > 125 && middle[1] < 130 && middle[2] == 0 && p[2] == 255 && inside > 1000 && inside < 1700;
    printf(ok ? "PASS\n" : "FAIL\n");
    return !ok;
}
