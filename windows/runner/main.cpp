#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "flutter_window.h"
#include "utils.h"

namespace {

constexpr const wchar_t kTitle[] = L"Project VortexQ8";

// Shows the window of the app that is already open, and returns whether there
// is one. Two copies of the app cannot use the same chats at the same time. A
// debug build is allowed next to the installed app, because tests use their own.
bool ShowOpenWindow() {
#ifdef NDEBUG
  // This process owns the mutex until it ends.
  HANDLE mutex = ::CreateMutexW(nullptr, FALSE, L"com.vortexq8.app");
  // An app that is just closing keeps it a little longer than its window.
  for (int tries = 0; tries < 50; ++tries) {
    if (::WaitForSingleObject(mutex, 100) != WAIT_TIMEOUT) {
      return false;
    }
    HWND window = ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", kTitle);
    if (window != nullptr) {
      if (::IsIconic(window)) {
        ::ShowWindow(window, SW_RESTORE);
      }
      ::SetForegroundWindow(window);
      return true;
    }
  }
  return true;
#else
  return false;
#endif
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  if (ShowOpenWindow()) {
    return EXIT_SUCCESS;
  }

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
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
  Win32Window::Size size(1280, 800);
  if (!window.Create(kTitle, origin, size)) {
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
