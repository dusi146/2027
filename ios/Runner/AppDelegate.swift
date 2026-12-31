import Flutter
import UIKit
import Photos
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let messenger = engineBridge.applicationRegistrar.messenger()

    // 1. Device Capability Detection (iPhone15,3 = iPhone 14 Pro Max)
    let deviceChannel = FlutterMethodChannel(name: "com.duvansi.app/device", binaryMessenger: messenger)
    deviceChannel.setMethodCallHandler { call, result in
      if call.method == "getDeviceInfo" {
        result([
          "brand": "Apple",
          "model": Self.hardwareIdentifier(),
          "platform": "ios",
          "osVersion": UIDevice.current.systemVersion
        ])
      } else {
        result(FlutterMethodNotImplemented)
      }
    }

    // 2. Private App Vault (`Application Support/vault/`)
    let vaultChannel = FlutterMethodChannel(name: "com.duvansi.app/vault", binaryMessenger: messenger)
    vaultChannel.setMethodCallHandler { call, result in
      let metaURL = Self.vaultRoot().appendingPathComponent("meta/journal_state.json")
      switch call.method {
      case "readState":
        let text = try? String(contentsOf: metaURL, encoding: .utf8)
        result(text)
      case "writeState":
        guard let args = call.arguments as? [String: Any],
              let json = args["json"] as? String else {
          result(false)
          return
        }
        do {
          try FileManager.default.createDirectory(
            at: metaURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
          )
          try json.write(to: metaURL, atomically: true, encoding: .utf8)
          result(true)
        } catch {
          result(FlutterError(code: "WRITE_ERR", message: error.localizedDescription, details: nil))
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    // 3. Smart Daily Reminders (UNUserNotificationCenter)
    let notifChannel = FlutterMethodChannel(name: "com.duvansi.app/notifications", binaryMessenger: messenger)
    notifChannel.setMethodCallHandler { call, result in
      let center = UNUserNotificationCenter.current()
      switch call.method {
      case "scheduleDailyReminders":
        guard let args = call.arguments as? [String: Any] else {
          result(false)
          return
        }
        center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
          guard granted else {
            result(false)
            return
          }
          center.removePendingNotificationRequests(withIdentifiers: ["duvansi_r1", "duvansi_r2"])
          if (args["r1Enabled"] as? Bool) == true {
            Self.schedule(
              id: "duvansi_r1",
              hour: args["r1Hour"] as? Int ?? 20,
              minute: args["r1Minute"] as? Int ?? 0,
              body: "Hôm nay bạn chưa lưu khoảnh khắc nào."
            )
          }
          if (args["r2Enabled"] as? Bool) == true {
            Self.schedule(
              id: "duvansi_r2",
              hour: args["r2Hour"] as? Int ?? 22,
              minute: args["r2Minute"] as? Int ?? 30,
              body: "Sắp hết ngày rồi, chụp nhanh 1 tấm giữ streak nhé!"
            )
          }
          result(true)
        }
      case "cancelTodayReminders":
        center.removePendingNotificationRequests(withIdentifiers: ["duvansi_r1", "duvansi_r2"])
        result(true)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private static func vaultRoot() -> URL {
    let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
    let dir = base.appendingPathComponent("vault", isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
  }

  private static func hardwareIdentifier() -> String {
    var systemInfo = utsname()
    uname(&systemInfo)
    let mirror = Mirror(reflecting: systemInfo.machine)
    return mirror.children.reduce("") { id, elem in
      guard let value = elem.value as? Int8, value != 0 else { return id }
      return id + String(UnicodeScalar(UInt8(value)))
    }
  }

  private static func schedule(id: String, hour: Int, minute: Int, body: String) {
    let content = UNMutableNotificationContent()
    content.title = "DUVANSI"
    content.body = body
    content.sound = .default

    var comps = DateComponents()
    comps.hour = hour
    comps.minute = minute
    let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
    let req = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
    UNUserNotificationCenter.current().add(req)
  }

  /// Mirrors a captured vault photo into custom Photos album `2027` when user opts in.
  /// Note: Apple iOS always keeps PHAsset items visible in Recents as well.
  static func mirrorToAlbum2027(imageURL: URL) {
    PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
      guard status == .authorized || status == .limited else { return }
      var albumPlaceholder: PHObjectPlaceholder?
      let fetchOptions = PHFetchOptions()
      fetchOptions.predicate = NSPredicate(format: "title = %@", "2027")
      let existing = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: fetchOptions)

      PHPhotoLibrary.shared().performChanges({
        let assetReq = PHAssetChangeRequest.creationRequestForAssetFromImage(atFileURL: imageURL)
        if let collection = existing.firstObject {
          let req = PHAssetCollectionChangeRequest(for: collection)
          if let placeholder = assetReq?.placeholderForCreatedAsset {
            req?.addAssets([placeholder] as NSArray)
          }
        } else {
          let createAlbum = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: "2027")
          albumPlaceholder = createAlbum.placeholderForCreatedAssetCollection
          if let placeholder = assetReq?.placeholderForCreatedAsset {
            createAlbum.addAssets([placeholder] as NSArray)
          }
        }
      }, completionHandler: { _, _ in _ = albumPlaceholder })
    }
  }
}
