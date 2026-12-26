#include "flutter_window.h"

#include <optional>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <shobjidl.h>
#include <shlobj.h>
#include <knownfolders.h>
#include <shellapi.h>
#include <wrl/client.h>
#include "resource.h"
#include "utils.h"

namespace {
NOTIFYICONDATAW tray{};
using Value=flutter::EncodableValue;
using Microsoft::WRL::ComPtr;
flutter::EncodableList Choose(HWND window, bool folder, bool images) {
  flutter::EncodableList paths;
  ComPtr<IFileOpenDialog> dialog;
  if (FAILED(CoCreateInstance(CLSID_FileOpenDialog, nullptr, CLSCTX_ALL,
                              IID_PPV_ARGS(&dialog)))) return paths;
  DWORD options=0;
  dialog->GetOptions(&options);
  dialog->SetOptions(options|FOS_FORCEFILESYSTEM|(folder?FOS_PICKFOLDERS:FOS_ALLOWMULTISELECT));
  if(images){
    COMDLG_FILTERSPEC types[]={{L"\u0424\u043e\u0442\u043e", L"*.png;*.jpg;*.jpeg;*.gif;*.bmp;*.webp;*.heic;*.avif;*.tiff"}};
    dialog->SetFileTypes(1,types);
    ComPtr<IShellItem> library;
    if(SUCCEEDED(SHGetKnownFolderItem(FOLDERID_Pictures,KF_FLAG_DEFAULT,nullptr,IID_PPV_ARGS(&library))))
      dialog->SetFolder(library.Get());
  }
  if (FAILED(dialog->Show(window))) return paths;
  ComPtr<IShellItemArray> items;
  if (FAILED(dialog->GetResults(&items))) return paths;
  DWORD count=0;
  items->GetCount(&count);
  for (DWORD i=0;i<count;++i) {
    ComPtr<IShellItem> item;
    PWSTR path=nullptr;
    if (SUCCEEDED(items->GetItemAt(i,&item)) &&
        SUCCEEDED(item->GetDisplayName(SIGDN_FILESYSPATH,&path))) {
      paths.emplace_back(Utf8FromUtf16(path));
      CoTaskMemFree(path);
    }
  }
  return paths;
}
}

#include "flutter/generated_plugin_registrant.h"

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  tray.cbSize=sizeof(tray);
  tray.hWnd=GetHandle();
  tray.uID=1;
  tray.uFlags=NIF_ICON|NIF_TIP|NIF_MESSAGE;
  tray.uCallbackMessage=WM_APP+10;
  tray.hIcon=LoadIcon(GetModuleHandle(nullptr),MAKEINTRESOURCE(IDI_APP_ICON));
  wcscpy_s(tray.szTip,L"AirDrop Connect");
  Shell_NotifyIconW(NIM_ADD,&tray);
  flutter::MethodChannel<Value> channel(flutter_controller_->engine()->messenger(),
    "air/native",&flutter::StandardMethodCodec::GetInstance());
  channel.SetMethodCallHandler([this](const auto& call,auto result){
    if(call.method_name()=="notify"){
      const auto& text=std::get<std::string>(*call.arguments());
      int n=MultiByteToWideChar(CP_UTF8,0,text.c_str(),-1,nullptr,0);
      std::wstring msg(n,L'\0');
      MultiByteToWideChar(CP_UTF8,0,text.c_str(),-1,msg.data(),n);
      tray.uFlags=NIF_INFO;
      tray.dwInfoFlags=NIIF_INFO;
      wcscpy_s(tray.szInfoTitle,L"AirDrop Connect");
      wcsncpy_s(tray.szInfo,msg.c_str(),_TRUNCATE);
      Shell_NotifyIconW(NIM_MODIFY,&tray);
      result->Success();
    }else{
      if(call.method_name()=="open"){
        const auto& text=std::get<std::string>(*call.arguments());
        int n=MultiByteToWideChar(CP_UTF8,0,text.c_str(),-1,nullptr,0);
        std::wstring path(n,L'\0');
        MultiByteToWideChar(CP_UTF8,0,text.c_str(),-1,path.data(),n);
        PIDLIST_ABSOLUTE item=nullptr;
        bool ok=false;
        if(SUCCEEDED(SHParseDisplayName(path.c_str(),nullptr,&item,0,nullptr))){
          ok=SUCCEEDED(SHOpenFolderAndSelectItems(item,0,nullptr,0));
          CoTaskMemFree(item);
        }
        result->Success(Value(ok));
      }else{
        result->Success(Value(Choose(GetHandle(),call.method_name()=="folder",call.method_name()=="photos")));
      }
    }
  });
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  Shell_NotifyIconW(NIM_DELETE,&tray);
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_APP+10:
      if(lparam==WM_LBUTTONUP || lparam==NIN_BALLOONUSERCLICK) {
        ShowWindow(hwnd,SW_RESTORE);
        SetForegroundWindow(hwnd);
      }
      return 0;
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
