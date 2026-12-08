#include "flutter_window.h"

#include <commdlg.h>
#include <dwmapi.h>
#include <flutter/standard_method_codec.h>
#include <shellapi.h>

#include <algorithm>
#include <cstdint>
#include <fstream>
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

std::string WideToUtf8(const wchar_t* wide) {
  if (!wide || wide[0] == L'\0') {
    return {};
  }
  int bytes_needed =
      ::WideCharToMultiByte(CP_UTF8, 0, wide, -1, nullptr, 0, nullptr, nullptr);
  if (bytes_needed <= 1) {
    return {};
  }
  std::string utf8(static_cast<size_t>(bytes_needed - 1), '\0');
  ::WideCharToMultiByte(CP_UTF8, 0, wide, -1, &utf8[0], bytes_needed, nullptr, nullptr);
  return utf8;
}

std::wstring Utf8ToWide(const std::string& utf8) {
  if (utf8.empty()) {
    return {};
  }
  int chars_needed =
      ::MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(), -1, nullptr, 0);
  if (chars_needed <= 1) {
    return {};
  }
  std::wstring wide(static_cast<size_t>(chars_needed - 1), L'\0');
  ::MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(), -1, &wide[0], chars_needed);
  return wide;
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
  std::string utf8 = WideToUtf8(file_buf);
  return utf8.empty() ? std::nullopt : std::optional<std::string>(utf8);
}

std::optional<std::string> PickJsonFileDialogUtf8(HWND owner) {
  wchar_t file_buf[MAX_PATH] = {};
  OPENFILENAMEW ofn = {};
  ofn.lStructSize = sizeof(ofn);
  ofn.hwndOwner = owner;
  ofn.lpstrFilter =
      L"Cookbook / JSON (*.chtobook.json;*.json)\0*.chtobook.json;*.json\0All Files (*.*)\0*.*\0";
  ofn.lpstrFile = file_buf;
  ofn.nMaxFile = MAX_PATH;
  ofn.Flags = OFN_PATHMUSTEXIST | OFN_FILEMUSTEXIST | OFN_NOCHANGEDIR;

  if (!::GetOpenFileNameW(&ofn)) {
    return std::nullopt;
  }
  std::string utf8 = WideToUtf8(file_buf);
  return utf8.empty() ? std::nullopt : std::optional<std::string>(utf8);
}

std::optional<std::string> PickDocumentDialogUtf8(HWND owner) {
  wchar_t file_buf[MAX_PATH] = {};
  OPENFILENAMEW ofn = {};
  ofn.lStructSize = sizeof(ofn);
  ofn.hwndOwner = owner;
  ofn.lpstrFilter =
      L"Word / Text / Cookbook (*.docx;*.txt;*.md;*.json)\0*.docx;*.txt;*.md;*.json\0All Files (*.*)\0*.*\0";
  ofn.lpstrFile = file_buf;
  ofn.nMaxFile = MAX_PATH;
  ofn.Flags = OFN_PATHMUSTEXIST | OFN_FILEMUSTEXIST | OFN_NOCHANGEDIR;

  if (!::GetOpenFileNameW(&ofn)) {
    return std::nullopt;
  }
  std::string utf8 = WideToUtf8(file_buf);
  return utf8.empty() ? std::nullopt : std::optional<std::string>(utf8);
}

std::optional<std::string> SaveJsonFileDialogUtf8(
    HWND owner, const std::string& suggested_name) {
  wchar_t file_buf[MAX_PATH] = {};
  std::wstring wide_name = Utf8ToWide(suggested_name);
  if (!wide_name.empty()) {
    wcsncpy_s(file_buf, MAX_PATH, wide_name.c_str(), _TRUNCATE);
  }
  OPENFILENAMEW ofn = {};
  ofn.lStructSize = sizeof(ofn);
  ofn.hwndOwner = owner;
  ofn.lpstrFilter =
      L"Cookbook JSON (*.chtobook.json;*.json)\0*.chtobook.json;*.json\0All Files (*.*)\0*.*\0";
  ofn.lpstrFile = file_buf;
  ofn.nMaxFile = MAX_PATH;
  ofn.lpstrDefExt = L"json";
  ofn.Flags = OFN_OVERWRITEPROMPT | OFN_NOCHANGEDIR;

  if (!::GetSaveFileNameW(&ofn)) {
    return std::nullopt;
  }
  std::string utf8 = WideToUtf8(file_buf);
  return utf8.empty() ? std::nullopt : std::optional<std::string>(utf8);
}

std::optional<std::string> ReadClipboardImageUtf8(
    HWND owner, const std::string& dest_dir_utf8) {
  if (!::OpenClipboard(owner)) {
    return std::nullopt;
  }
  struct ClipboardCloser {
    ~ClipboardCloser() { ::CloseClipboard(); }
  } closer;

  if (HANDLE h_dib = ::GetClipboardData(CF_DIB)) {
    SIZE_T dib_size = ::GlobalSize(h_dib);
    if (dib_size >= sizeof(BITMAPINFOHEADER)) {
      const void* dib_ptr = ::GlobalLock(h_dib);
      if (dib_ptr != nullptr) {
        const auto* bih = static_cast<const BITMAPINFOHEADER*>(dib_ptr);
        DWORD clr_used = bih->biClrUsed;
        DWORD palette_entries = 0;
        if (bih->biBitCount <= 8) {
          palette_entries = (clr_used != 0) ? clr_used : (1u << bih->biBitCount);
        } else if (clr_used != 0) {
          palette_entries = clr_used;
        }
        DWORD bitfields_bytes = 0;
        if (bih->biSize == sizeof(BITMAPINFOHEADER) &&
            bih->biCompression == BI_BITFIELDS) {
          bitfields_bytes = 3 * static_cast<DWORD>(sizeof(DWORD));
        }

        BITMAPFILEHEADER bfh = {};
        bfh.bfType = 0x4D42;  // 'BM'
        bfh.bfSize = static_cast<DWORD>(sizeof(BITMAPFILEHEADER) + dib_size);
        bfh.bfOffBits = static_cast<DWORD>(sizeof(BITMAPFILEHEADER)) +
                        bih->biSize +
                        palette_entries * static_cast<DWORD>(sizeof(RGBQUAD)) +
                        bitfields_bytes;

        std::wstring wide_dir = Utf8ToWide(dest_dir_utf8);
        if (!wide_dir.empty()) {
          ::CreateDirectoryW(wide_dir.c_str(), nullptr);
          std::wstring out_path =
              wide_dir + L"\\clip_" + std::to_wstring(::GetTickCount64()) + L".bmp";
          std::ofstream out(out_path, std::ios::binary | std::ios::trunc);
          if (out.is_open()) {
            out.write(reinterpret_cast<const char*>(&bfh), sizeof(bfh));
            out.write(static_cast<const char*>(dib_ptr),
                      static_cast<std::streamsize>(dib_size));
            out.close();
            ::GlobalUnlock(h_dib);
            std::string utf8 = WideToUtf8(out_path.c_str());
            return utf8.empty() ? std::nullopt : std::optional<std::string>(utf8);
          }
        }
        ::GlobalUnlock(h_dib);
      }
    }
  }

  if (HANDLE h_drop = ::GetClipboardData(CF_HDROP)) {
    auto drop = reinterpret_cast<HDROP>(h_drop);
    UINT count = ::DragQueryFileW(drop, 0xFFFFFFFF, nullptr, 0);
    if (count >= 1) {
      wchar_t path_buf[MAX_PATH] = {};
      if (::DragQueryFileW(drop, 0, path_buf, MAX_PATH) > 0) {
        std::wstring path_w(path_buf);
        std::wstring lower = path_w;
        std::transform(lower.begin(), lower.end(), lower.begin(), ::towlower);
        const bool is_img =
            (lower.size() >= 4 && lower.rfind(L".png") == lower.size() - 4) ||
            (lower.size() >= 4 && lower.rfind(L".jpg") == lower.size() - 4) ||
            (lower.size() >= 5 && lower.rfind(L".jpeg") == lower.size() - 5) ||
            (lower.size() >= 5 && lower.rfind(L".webp") == lower.size() - 5) ||
            (lower.size() >= 4 && lower.rfind(L".bmp") == lower.size() - 4);
        if (is_img) {
          std::string utf8 = WideToUtf8(path_buf);
          return utf8.empty() ? std::nullopt : std::optional<std::string>(utf8);
        }
      }
    }
  }

  return std::nullopt;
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
        } else if (call.method_name() == "readClipboardImage") {
          std::string dest_dir;
          if (const auto* args =
                  std::get_if<flutter::EncodableMap>(call.arguments())) {
            auto it = args->find(flutter::EncodableValue("destDir"));
            if (it != args->end()) {
              if (const auto* val = std::get_if<std::string>(&it->second)) {
                dest_dir = *val;
              }
            }
          }
          auto clipped = ReadClipboardImageUtf8(GetHandle(), dest_dir);
          if (clipped.has_value()) {
            result->Success(flutter::EncodableValue(*clipped));
          } else {
            result->Success();
          }
        } else if (call.method_name() == "pickJsonFile") {
          auto picked = PickJsonFileDialogUtf8(GetHandle());
          if (picked.has_value()) {
            result->Success(flutter::EncodableValue(*picked));
          } else {
            result->Success();
          }
        } else if (call.method_name() == "pickDocument") {
          auto picked = PickDocumentDialogUtf8(GetHandle());
          if (picked.has_value()) {
            result->Success(flutter::EncodableValue(*picked));
          } else {
            result->Success();
          }
        } else if (call.method_name() == "saveJsonFile") {
          std::string suggested = "cookbook.chtobook.json";
          if (const auto* args =
                  std::get_if<flutter::EncodableMap>(call.arguments())) {
            auto it = args->find(flutter::EncodableValue("suggestedName"));
            if (it != args->end()) {
              if (const auto* val = std::get_if<std::string>(&it->second)) {
                suggested = *val;
              }
            }
          }
          auto saved = SaveJsonFileDialogUtf8(GetHandle(), suggested);
          if (saved.has_value()) {
            result->Success(flutter::EncodableValue(*saved));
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
