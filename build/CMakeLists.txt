# Dawn as one static library with everything it needs inside. Dawn's own build does the work; what is here is ours.
cmake_minimum_required(VERSION 3.24)
project(dawn_binaries C CXX)
cmake_path(SET dawn NORMALIZE "${CMAKE_CURRENT_SOURCE_DIR}/../dawn")

if(WIN32)
    # Microsoft's message compiler, which the shader compiler's build calls by name.
    add_executable(mc IMPORTED GLOBAL)
    set_target_properties(mc PROPERTIES IMPORTED_LOCATION "${CMAKE_CURRENT_SOURCE_DIR}/windows/mc")

    # Dawn and the shader compiler spell two of Windows' headers with capitals, and MinGW's have none. Only a file system
    # that tells the names apart needs these, and on another they would include themselves.
    if(NOT EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/windows/OBJIDL.H")
        file(WRITE "${CMAKE_BINARY_DIR}/capitals/Windows.h" "#include <windows.h>\n")
        file(WRITE "${CMAKE_BINARY_DIR}/capitals/ObjIdl.h" "#include <objidl.h>\n")
        include_directories("${CMAKE_BINARY_DIR}/capitals")
    endif()
endif()

add_subdirectory("${dawn}" dawn)

set(inside webgpu_dawn_objects)
if(WIN32)
    set(compiler "${dawn}/third_party/directx-shader-compiler/src")
    set(headers "${CMAKE_CURRENT_SOURCE_DIR}/windows")

    set_source_files_properties("${dawn}/src/dawn/common/DynamicLib.cpp"
        TARGET_DIRECTORY dawn_common
        PROPERTIES COMPILE_OPTIONS "-include;${CMAKE_CURRENT_SOURCE_DIR}/windows/open.h")

    # It calls std::getenv and includes only <stdlib.h>.
    set_source_files_properties("${dawn}/src/tint/utils/system/env_windows.cc"
        TARGET_DIRECTORY tint_utils_system
        PROPERTIES COMPILE_OPTIONS "-include;cstdlib")

    # It uses HRESULT and includes only <winerror.h>.
    set_source_files_properties("${dawn}/src/dawn/native/d3d/D3DError.cpp"
        TARGET_DIRECTORY webgpu_dawn_objects dawn_native_objects
        PROPERTIES COMPILE_OPTIONS "-include;windows.h")
    foreach(target dawn_native_objects webgpu_dawn_objects)
        target_include_directories(${target} PRIVATE "${headers}/dawn")
    endforeach()

    # Two names newer than MinGW's d3d12.h, as Microsoft's has them.
    set_source_files_properties("${dawn}/src/dawn/native/d3d12/D3D12Info.cpp"
        TARGET_DIRECTORY dawn_native_objects
        PROPERTIES COMPILE_OPTIONS "-DD3D_SHADER_MODEL_6_8=D3D_SHADER_MODEL(0x68);-DD3D_SHADER_MODEL_6_9=D3D_SHADER_MODEL(0x69)")

    # The sources of its DLL, without the DLL's own resource and export list.
    get_target_property(names dxcompiler SOURCES)
    list(FILTER names INCLUDE REGEX "\\.cpp$")
    set(sources)
    foreach(name IN LISTS names)
        cmake_path(ABSOLUTE_PATH name BASE_DIRECTORY "${compiler}/tools/clang/tools/dxcompiler")
        list(APPEND sources "${name}")
    endforeach()
    add_library(shader_compiler OBJECT ${sources} windows/shader_compiler.cpp windows/uuid.cpp)
    set_source_files_properties("${compiler}/tools/clang/tools/dxcompiler/DXCompiler.cpp" PROPERTIES COMPILE_DEFINITIONS "DllMain=ShaderCompilerMain")
    foreach(property COMPILE_DEFINITIONS COMPILE_OPTIONS INCLUDE_DIRECTORIES LINK_LIBRARIES CXX_STANDARD)
        get_target_property(value dxcompiler ${property})
        if(value)
            set_property(TARGET shader_compiler PROPERTY ${property} "${value}")
        endif()
    endforeach()
    get_directory_property(definitions DIRECTORY "${compiler}/tools/clang/tools/dxcompiler" COMPILE_DEFINITIONS)
    set_property(TARGET shader_compiler APPEND PROPERTY COMPILE_DEFINITIONS ${definitions})
    get_directory_property(generated DIRECTORY "${compiler}/tools/clang/tools/dxcompiler" BINARY_DIR)
    target_include_directories(shader_compiler PRIVATE "${generated}" "${compiler}/tools/clang/tools/dxcompiler")
    get_target_property(needs dxcompiler MANUALLY_ADDED_DEPENDENCIES)
    add_dependencies(shader_compiler ${needs} DxcEtw DxcDisassembler_inc)

    # Headers that only Microsoft's compiler comes with.
    get_all_targets_recursive(targets "${compiler}")
    foreach(target IN LISTS targets ITEMS shader_compiler)
        get_target_property(type ${target} TYPE)
        if(type MATCHES "LIBRARY|EXECUTABLE" AND NOT type STREQUAL "INTERFACE_LIBRARY")
            target_include_directories(${target} PRIVATE "${headers}")
            target_compile_options(${target} PRIVATE "SHELL:-include ${headers}/standard.h" -w)
            target_compile_definitions(${target} PRIVATE DXC_API_IMPORT=)
        endif()
    endforeach()
    list(APPEND inside shader_compiler)
endif()

find_package(Threads REQUIRED)
bundle_libraries(dawn_inside STATIC ${inside})
set_target_properties(dawn_inside PROPERTIES OUTPUT_NAME webgpu_dawn ARCHIVE_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/inside")
