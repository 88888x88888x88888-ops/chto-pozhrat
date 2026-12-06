#include "flutter_window.h"

#include <commdlg.h>
#include <dwmapi.h>
#include <flutter/standard_method_codec.h>

#include <optional>
#include <string>

#include "flutter/generated_plugin_registrant.h"

namespace {
struct ACCENT_POLICY {
  int AccentState;
  int AccentFlags;
  unsigned int GradientColor;
  int AnimationId;
};

struct WINDOWCOMPOSITIONATTRIBDATA {
  int Attrib;
  void* pvData;
  size_t cbData;
};

void EnableFrostedGlassBackdrop(HWND hwnd) {
  MARGINS margins = {-1, -1, -1, -1};
  ::DwmExtendFrameIntoClientArea(hwnd, &margins);

  bool acrylicApplied = false;
  if (HMODULE dwm = ::LoadLibraryW(L"dwmapi.dll")) {
    using DwmSetAttrFn = HRESULT(WINAPI*)(HWND, DWORD, LPCVOID, DWORD);
    if (auto fn = reinterpret_cast<DwmSetAttrFn>(
            ::GetProcAddress(dwm, "DwmSetWindowAttribute"))) {
      BOOL dark = TRUE;
      fn(hwnd, 20 /* DWMWA_USE_IMMERSIVE_DARK_MODE */, &dark, sizeof(dark));

      DWORD corner = 2 /* DWMWCP_ROUND */;
      fn(hwnd, 33 /* DWMWA_WINDOW_CORNER_PREFERENCE */, &corner, sizeof(corner));

      DWORD backdrop = 3 /* DWMSBT_TRANSIENTWINDOW (Acrylic) */;
      HRESULT hr = fn(hwnd, 38 /* DWMWA_SYSTEMBACKDROP_TYPE */, &backdrop, sizeof(backdrop));
      acrylicApplied = SUCCEEDED(hr);
    }
    ::FreeLibrary(dwm);
  }

  if (!acrylicApplied) {
    if (HMODULE user32 = ::GetModuleHandleW(L"user32.dll")) {
      using SetCompFn = BOOL(WINAPI*)(HWND, WINDOWCOMPOSITIONATTRIBDATA*);
      if (auto setComp = reinterpret_cast<SetCompFn>(
              ::GetProcAddress(user32, "SetWindowCompositionAttribute"))) {
        ACCENT_POLICY accent = {4 /* ACCENT_ENABLE_ACRYLICBLURBEHIND */, 0, 0xC81A110C, 0};
        WINDOWCOMPOSITIONATTRIBDATA data = {19 /* WCA_ACCENT_POLICY */, &accent, sizeof(accent)};
        setComp(hwnd, &data);
      }
    }
  }
}

std::optional<std::string> PickImageDialogUtf8(HWND owner) {
  wchar_t file_buf[MAX_PATH] = {};
  OPENFILENAMEW ofn = {};
  ofn.lStructSize = sizeof(ofn);
  ofn.hwndOwner = owner;
  ofn.lpstrFilter = L"Images\0*.png;*.jpg;*.jpeg;*.webp;*.bmp\0All Files\0*.*\0";
  ofn.lpstrFile = file_buf;
  ofn.nMaxFile = MAX_PATH;
  ofn.Flags = OFN_PATHMUSTEXIST | OFN_FILEMUSTEXIST | OFN_NOCHANGEDIR;

  if (!::GetOpenFileNameW(&ofn)) {
    return std::nullopt;
  }

  int bytes_needed =
      ::WideCharToMultiByte(CP_UTF8, 0, file_buf, -1, nullptr, 0, nullptr, nullptr);
  if (bytes_needed <= 1) {
    return std::nullopt;
  }
  std::string utf8(static_cast<size_t>(bytes_needed - 1), '\0');
  ::WideCharToMultiByte(CP_UTF8, 0, file_buf, -1, &utf8[0], bytes_needed, nullptr, nullptr);
  return utf8;
}
}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());

  platform_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "ru.dimsotis.chto_pozhrat/platform",
          &flutter::StandardMethodCodec::GetInstance());
  platform_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
        if (call.method_name() == "pickImage") {
          auto picked = PickImageDialogUtf8(GetHandle());
          if (picked.has_value()) {
            result->Success(flutter::EncodableValue(*picked));
          } else {
            result->Success();
          }
        } else if (call.method_name() == "windowStartDrag") {
          ::ReleaseCapture();
          ::SendMessageW(GetHandle(), WM_NCLBUTTONDOWN, HTCAPTION, 0);
          result->Success();
        } else if (call.method_name() == "windowMinimize") {
          ::ShowWindow(GetHandle(), SW_MINIMIZE);
          result->Success();
        } else if (call.method_name() == "windowToggleMaximize") {
          ::ShowWindow(
              GetHandle(),
              ::IsZoomed(GetHandle()) ? SW_RESTORE : SW_MAXIMIZE);
          result->Success();
        } else if (call.method_name() == "windowClose") {
          ::PostMessageW(GetHandle(), WM_CLOSE, 0, 0);
          result->Success();
        } else {
          result->NotImplemented();
        }
      });

  SetChildContent(flutter_controller_->view()->GetNativeWindow());
  EnableFrostedGlassBackdrop(GetHandle());
  ::SetWindowPos(GetHandle(), nullptr, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE |
                     SWP_FRAMECHANGED);
  RECT updated_area = GetClientArea();
  ::MoveWindow(flutter_controller_->view()->GetNativeWindow(), updated_area.left,
               updated_area.top, updated_area.right - updated_area.left,
               updated_area.bottom - updated_area.top, TRUE);

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  platform_channel_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
