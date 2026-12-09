#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <string>

#include "flutter_window.h"
#include "utils.h"

namespace {

std::wstring ResolveAppRoot() {
  wchar_t override_path[MAX_PATH] = {0};
  if (::GetEnvironmentVariableW(L"COMMITREE_ROOT", override_path, MAX_PATH) > 0) {
    std::wstring path(override_path);
    return path.empty() || path.back() == L'\\' ? path : path + L'\\';
  }

  wchar_t executable_path[MAX_PATH] = {0};
  const DWORD length = ::GetModuleFileNameW(nullptr, executable_path, MAX_PATH);
  if (length == 0 || length >= MAX_PATH) return std::wstring();

  std::wstring directory(executable_path);
  const size_t separator = directory.find_last_of(L"\\/");
  if (separator == std::wstring::npos) return std::wstring();
  directory.erase(separator + 1);

  std::wstring probe = directory;
  for (int i = 0; i < 8; ++i) {
    if (::GetFileAttributesW((probe + L"pubspec.yaml").c_str()) !=
            INVALID_FILE_ATTRIBUTES ||
        ::GetFileAttributesW((probe + L"res").c_str()) !=
            INVALID_FILE_ATTRIBUTES) {
      return probe;
    }
    if (probe.size() < 4) break;
    const size_t parent_separator = probe.find_last_of(L"\\/", probe.size() - 2);
    if (parent_separator == std::wstring::npos) break;
    probe.erase(parent_separator + 1);
  }
  return directory;
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Redirect Dart VM temp files into the app-owned .tmp directory
  const std::wstring root = ResolveAppRoot();
  if (!root.empty()) {
    const std::wstring temp_dir = root + L".tmp";
    ::CreateDirectoryW(temp_dir.c_str(), nullptr);
    ::SetEnvironmentVariableW(L"TMP", temp_dir.c_str());
    ::SetEnvironmentVariableW(L"TEMP", temp_dir.c_str());
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"commitree", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
