#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <string>

#include "app_links/app_links_plugin_c_api.h"

#include "flutter_window.h"
#include "utils.h"

// Makes nomnom:// links open this program, and lets the NomNom button in browsers find
// the command next to it. For this user only. Done at every start, because there is no
// installer and the folder can move.
static void RegisterLinks() {
  wchar_t path[MAX_PATH];
  DWORD length = ::GetModuleFileNameW(nullptr, path, MAX_PATH);
  if (length == 0 || length == MAX_PATH) {
    return;
  }
  auto set = [](const wchar_t *key, const wchar_t *name,
                const std::wstring &value) {
    ::RegSetKeyValueW(HKEY_CURRENT_USER, key, name, REG_SZ, value.c_str(),
                      static_cast<DWORD>((value.size() + 1) * sizeof(wchar_t)));
  };
  set(L"Software\\Classes\\nomnom", nullptr, L"URL:NomNom Bookmarks");
  set(L"Software\\Classes\\nomnom", L"URL Protocol", L"");
  set(L"Software\\Classes\\nomnom\\shell\\open\\command", nullptr,
      L"\"" + std::wstring(path) + L"\" \"%1\"");

  std::wstring host(path);
  host = host.substr(0, host.find_last_of(L'\\') + 1) + L"nomnom-browser.json";
  for (const wchar_t *browser : {L"Google\\Chrome", L"Chromium", L"Microsoft\\Edge"}) {
    set((L"Software\\" + std::wstring(browser) +
         L"\\NativeMessagingHosts\\io.github.gregbell.nomnom")
            .c_str(),
        nullptr, host);
  }
}

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // A nomnom:// link opened while the app runs goes to the open window.
  if (SendAppLinkToInstance()) {
    return EXIT_SUCCESS;
  }
  RegisterLinks();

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
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"NomNom Bookmarks", origin, size)) {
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
