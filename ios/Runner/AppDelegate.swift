import Flutter
import UIKit
import WebKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let academicChannelName = "newclass/native"
  private let academicHost = "jwgl.tjrac.edu.cn"

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let channel = FlutterMethodChannel(
      name: academicChannelName,
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(FlutterMethodNotImplemented)
        return
      }
      switch call.method {
      case "getCookies":
        let args = call.arguments as? [String: Any]
        self.getCookies(rawUrl: args?["url"] as? String, result: result)
      case "clearCookies":
        self.clearCookies(result: result)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func allowedAcademicUrl(_ raw: String?) -> URL? {
    guard
      let raw,
      let url = URL(string: raw),
      url.scheme?.lowercased() == "http",
      url.host?.lowercased() == academicHost
    else {
      return nil
    }
    return URL(string: "http://\(academicHost)")
  }

  private func cookieMatches(_ cookie: HTTPCookie, targetURL: URL) -> Bool {
    guard let targetHost = targetURL.host?.lowercased() else { return false }
    let targetScheme = targetURL.scheme?.lowercased() ?? "http"
    if cookie.isSecure && targetScheme != "https" {
      return false
    }
    if let expiresDate = cookie.expiresDate, expiresDate <= Date() {
      return false
    }

    let rawDomain = cookie.domain.lowercased()
    let domainMatches: Bool
    if rawDomain.hasPrefix(".") {
      let bareDomain = String(rawDomain.dropFirst())
      domainMatches = targetHost == bareDomain || targetHost.hasSuffix(".\(bareDomain)")
    } else {
      domainMatches = targetHost == rawDomain
    }
    if !domainMatches {
      return false
    }

    let targetPath = targetURL.path.isEmpty ? "/" : targetURL.path
    let cookiePath = cookie.path.isEmpty ? "/" : cookie.path
    if cookiePath == "/" {
      return true
    }
    if targetPath == cookiePath {
      return true
    }
    let normalizedCookiePath = cookiePath.hasSuffix("/") ? cookiePath : "\(cookiePath)/"
    return targetPath.hasPrefix(normalizedCookiePath)
  }

  private func getCookies(rawUrl: String?, result: @escaping FlutterResult) {
    guard let targetURL = allowedAcademicUrl(rawUrl) else {
      result(
        FlutterError(
          code: "bad_args",
          message: "Only the official academic portal is allowed",
          details: nil
        )
      )
      return
    }
    DispatchQueue.main.async {
      WKWebsiteDataStore.default().httpCookieStore.getAllCookies { [weak self] cookies in
        guard let self else {
          result("")
          return
        }
        let header = cookies
          .filter { self.cookieMatches($0, targetURL: targetURL) }
          .map { "\($0.name)=\($0.value)" }
          .joined(separator: "; ")
        result(header)
      }
    }
  }

  private func clearCookies(result: @escaping FlutterResult) {
    DispatchQueue.main.async {
      let store = WKWebsiteDataStore.default().httpCookieStore
      store.getAllCookies { cookies in
        let academicCookies = cookies.filter { cookie in
          let domain = cookie.domain.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
          return domain == self.academicHost
        }
        if academicCookies.isEmpty {
          result(true)
          return
        }
        let group = DispatchGroup()
        for cookie in academicCookies {
          group.enter()
          store.delete(cookie) {
            group.leave()
          }
        }
        group.notify(queue: .main) {
          result(true)
        }
      }
    }
  }
}
