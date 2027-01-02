import AVFoundation
import CoreImage
import CoreLocation
import CryptoKit
import Flutter
import ImageIO
import Metal
import MetalKit
import Photos
import PhotosUI
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let locationHelper = LocationHelper()
  private let avatarPicker = AvatarPickerHelper()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  // Show notification banners even when app is in foreground (useful for "Thử ngay")
  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    completionHandler([.banner, .sound, .list])
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let registrar = engineBridge.applicationRegistrar
    let messenger = registrar.messenger()

    // Register GPU-filtered AVFoundation camera PlatformView & inline native Video/Live player
    registrar.register(DuvansiCameraViewFactory(), withId: "com.duvansi.app/camera_view")
    registrar.register(DuvansiVideoPlayerFactory(messenger: messenger), withId: "com.duvansi.app/video_view")

    // 1. Device Capability Detection (silent under-the-hood optimization)
    let deviceChannel = FlutterMethodChannel(name: "com.duvansi.app/device", binaryMessenger: messenger)
    deviceChannel.setMethodCallHandler { call, result in
      switch call.method {
      case "getDeviceInfo":
        result([
          "brand": "Apple",
          "model": Self.hardwareIdentifier(),
          "platform": "ios",
          "osVersion": UIDevice.current.systemVersion,
        ])
      case "getGoogleSignInConfig":
        let clientId = (Bundle.main.object(forInfoDictionaryKey: "GIDClientID") as? String)?
          .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        var reversed = ""
        if clientId.hasSuffix(".apps.googleusercontent.com") {
          let prefix = clientId.replacingOccurrences(of: ".apps.googleusercontent.com", with: "")
          reversed = "com.googleusercontent.apps.\(prefix)"
        }
        var hasScheme = false
        if !reversed.isEmpty,
           let urlTypes = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]] {
          for entry in urlTypes {
            if let schemes = entry["CFBundleURLSchemes"] as? [String],
               schemes.contains(where: { $0.caseInsensitiveCompare(reversed) == .orderedSame }) {
              hasScheme = true
              break
            }
          }
        }
        result([
          "clientId": clientId,
          "hasUrlScheme": hasScheme,
        ])
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    // 2. Permissions Hub (request all once + live status for Tôi tab)
    let permChannel = FlutterMethodChannel(name: "com.duvansi.app/permissions", binaryMessenger: messenger)
    permChannel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { return }
      switch call.method {
      case "getStatus":
        self.fetchPermissionStatus { map in result(map) }
      case "requestAll":
        AVCaptureDevice.requestAccess(for: .video) { _ in
          AVCaptureDevice.requestAccess(for: .audio) { _ in
            self.locationHelper.requestAuthorization {
              UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in
                DispatchQueue.main.async {
                  CameraViewHolder.activeView?.configureAndStart()
                  self.fetchPermissionStatus { map in result(map) }
                }
              }
            }
          }
        }
      case "requestSingle":
        let args = call.arguments as? [String: Any]
        let key = args?["key"] as? String ?? ""
        switch key {
        case "camera":
          AVCaptureDevice.requestAccess(for: .video) { _ in
            DispatchQueue.main.async {
              CameraViewHolder.activeView?.configureAndStart()
              self.fetchPermissionStatus { map in result(map) }
            }
          }
        case "microphone":
          AVCaptureDevice.requestAccess(for: .audio) { _ in
            DispatchQueue.main.async {
              CameraViewHolder.activeView?.ensureAudioInputIfAuthorized()
              self.fetchPermissionStatus { map in result(map) }
            }
          }
        case "location":
          self.locationHelper.requestAuthorization {
            DispatchQueue.main.async {
              self.fetchPermissionStatus { map in result(map) }
            }
          }
        case "notifications":
          UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in
            DispatchQueue.main.async {
              self.fetchPermissionStatus { map in result(map) }
            }
          }
        default:
          self.fetchPermissionStatus { map in result(map) }
        }
      case "openAppSettings":
        if let url = URL(string: UIApplication.openSettingsURLString) {
          UIApplication.shared.open(url)
        }
        result(true)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    // 3. Location lookup (CoreLocation + CLGeocoder Vietnamese label)
    let locationChannel = FlutterMethodChannel(name: "com.duvansi.app/location", binaryMessenger: messenger)
    locationChannel.setMethodCallHandler { [weak self] call, result in
      if call.method == "getCurrentLocation" {
        self?.locationHelper.fetchCurrentLocation { locMap in
          DispatchQueue.main.async { result(locMap) }
        }
      } else {
        result(FlutterMethodNotImplemented)
      }
    }

    // 4. Private App Vault (`Application Support/vault/`) + Custom Avatar Picker
    let vaultChannel = FlutterMethodChannel(name: "com.duvansi.app/vault", binaryMessenger: messenger)
    vaultChannel.setMethodCallHandler { [weak self] call, result in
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
      case "pickAvatar":
        DispatchQueue.main.async {
          guard let rootVC = self?.topViewController() else {
            result(nil)
            return
          }
          self?.avatarPicker.pickSquareAvatar(from: rootVC, saveTo: Self.vaultRoot().appendingPathComponent("meta")) { path in
            result(path)
          }
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    // 5. Real AVFoundation Camera controls, GPU live filters, Live Photo & Video capture
    let cameraChannel = FlutterMethodChannel(name: "com.duvansi.app/camera", binaryMessenger: messenger)
    cameraChannel.setMethodCallHandler { call, result in
      let camView = CameraViewHolder.activeView
      let args = call.arguments as? [String: Any]
      switch call.method {
      case "setZoom":
        let z = args?["zoomRatio"] as? Double ?? 1.0
        camView?.setZoomRatio(CGFloat(z))
        result(true)
      case "setEv":
        let ev = args?["evBias"] as? Double ?? 0.0
        camView?.setEvBias(Float(ev))
        result(true)
      case "setFlash":
        camView?.setFlash(args?["flashMode"] as? String ?? "auto")
        result(true)
      case "setFilter":
        camView?.setFilter(args?["filterId"] as? String ?? "original")
        result(true)
      case "setLivePhoto":
        camView?.setLivePhoto(args?["enabled"] as? Bool ?? false)
        result(true)
      case "setMode":
        camView?.setMode(args?["mode"] as? String ?? "photo")
        result(true)
      case "setConfig":
        let aspect = args?["aspectRatio"] as? String ?? "4:3"
        let high = args?["qualityHigh"] as? Bool ?? true
        camView?.setConfig(aspectRatio: aspect, qualityHigh: high)
        result(true)
      case "switchFacing":
        camView?.switchFacing()
        result(true)
      case "setFacing":
        let front = args?["front"] as? Bool ?? false
        camView?.setFacing(front: front)
        result(true)
      case "focusAt":
        let nx = args?["nx"] as? Double ?? 0.5
        let ny = args?["ny"] as? Double ?? 0.5
        let lock = args?["lock"] as? Bool ?? false
        camView?.focusAt(nx: CGFloat(nx), ny: CGFloat(ny), lock: lock)
        result(true)
      case "restartCamera":
        camView?.configureAndStart()
        result(true)
      case "capturePhoto":
        guard let camView = camView else {
          result(FlutterError(code: "NO_CAMERA", message: "Camera preview not attached", details: nil))
          return
        }
        let photoId = args?["photoId"] as? String ?? "ph_\(Int(Date().timeIntervalSince1970 * 1000))"
        let dayKey = args?["dayKey"] as? String ?? "2027-01-01"
        let filterId = args?["filterId"] as? String ?? "original"
        let mirrorToAlbum = args?["mirrorToAlbum"] as? Bool ?? false
        let livePhoto = args?["livePhoto"] as? Bool ?? false
        let parts = dayKey.split(separator: "-")
        let year = parts.count > 0 ? String(parts[0]) : "2027"
        let month = parts.count > 1 ? String(parts[1]) : "01"

        let origURL = Self.vaultRoot().appendingPathComponent("originals/\(year)/\(month)/\(dayKey)_\(photoId).jpg")
        let thumbURL = Self.vaultRoot().appendingPathComponent("thumbs/\(year)/\(month)/\(dayKey)_\(photoId)_sm.jpg")
        let liveMovURL = Self.vaultRoot().appendingPathComponent("originals/\(year)/\(month)/\(dayKey)_\(photoId)_live.mov")

        camView.capturePhoto(
          to: origURL,
          thumbURL: thumbURL,
          liveMovURL: livePhoto ? liveMovURL : nil,
          filterId: filterId,
          onSuccess: { meta in
            if mirrorToAlbum {
              let paired = (meta["liveVideoPath"] as? String).map { URL(fileURLWithPath: $0) }
              Self.mirrorToAlbum2027(imageURL: origURL, liveVideoURL: paired)
            }
            DispatchQueue.main.async { result(meta) }
          },
          onError: { err in
            DispatchQueue.main.async {
              result(FlutterError(code: "CAPTURE_ERR", message: err, details: nil))
            }
          }
        )
      case "startVideoRecording":
        guard let camView = camView else {
          result(false)
          return
        }
        let videoId = args?["videoId"] as? String ?? "vid_\(Int(Date().timeIntervalSince1970 * 1000))"
        let dayKey = args?["dayKey"] as? String ?? "2027-01-01"
        let filterId = args?["filterId"] as? String ?? "original"
        let mirrorToAlbum = args?["mirrorToAlbum"] as? Bool ?? false
        let parts = dayKey.split(separator: "-")
        let year = parts.count > 0 ? String(parts[0]) : "2027"
        let month = parts.count > 1 ? String(parts[1]) : "01"
        let videoURL = Self.vaultRoot().appendingPathComponent("originals/\(year)/\(month)/\(dayKey)_\(videoId).mov")
        let thumbURL = Self.vaultRoot().appendingPathComponent("thumbs/\(year)/\(month)/\(dayKey)_\(videoId)_sm.jpg")
        let ok = camView.startVideoRecording(
          to: videoURL,
          thumbURL: thumbURL,
          filterId: filterId,
          mirrorToAlbum: mirrorToAlbum
        )
        result(ok)
      case "stopVideoRecording":
        guard let camView = camView else {
          result(nil)
          return
        }
        camView.stopVideoRecording { meta in
          DispatchQueue.main.async { result(meta) }
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    // 6. Dynamic Custom Reminders (UNUserNotificationCenter)
    let notifChannel = FlutterMethodChannel(name: "com.duvansi.app/notifications", binaryMessenger: messenger)
    notifChannel.setMethodCallHandler { call, result in
      let center = UNUserNotificationCenter.current()
      switch call.method {
      case "scheduleCustomReminders":
        let args = call.arguments as? [String: Any]
        let items = args?["items"] as? [[String: Any]] ?? []
        let skipToday = args?["skipToday"] as? Bool ?? false
        Self.rescheduleReminders(center: center, items: items, skipToday: skipToday)
        result(true)
      case "cancelTodayReminders":
        Self.rescheduleFromVault(center: center, skipToday: true)
        result(true)
      case "sendTestNotification":
        center.getNotificationSettings { settings in
          guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else {
            DispatchQueue.main.async { result(false) }
            return
          }
          let content = UNMutableNotificationContent()
          content.title = "Rì Cáp"
          content.body = "Thông báo đang hoạt động tốt rồi nhé!"
          content.sound = .default
          let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1.0, repeats: false)
          let req = UNNotificationRequest(identifier: "ricap_test_notif", content: content, trigger: trigger)
          center.add(req) { err in
            DispatchQueue.main.async { result(err == nil) }
          }
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func fetchPermissionStatus(completion: @escaping ([String: Bool]) -> Void) {
    let camOk = AVCaptureDevice.authorizationStatus(for: .video) == .authorized
    let micOk = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    let locStatus = locationHelper.currentStatus()
    let locOk = locStatus == .authorizedWhenInUse || locStatus == .authorizedAlways
    UNUserNotificationCenter.current().getNotificationSettings { settings in
      let notifOk = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
      DispatchQueue.main.async {
        completion([
          "camera": camOk,
          "microphone": micOk,
          "location": locOk,
          "notifications": notifOk,
        ])
      }
    }
  }

  private func topViewController() -> UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let window = scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? scenes.first?.windows.first
    var vc = window?.rootViewController
    while let presented = vc?.presentedViewController {
      vc = presented
    }
    return vc
  }

  static func vaultRoot() -> URL {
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

  private static func rescheduleReminders(
    center: UNUserNotificationCenter,
    items: [[String: Any]],
    skipToday: Bool
  ) {
    let ids = (0..<25).map { "ricap_rem_\($0)" }
    center.removePendingNotificationRequests(withIdentifiers: ids)

    let cal = Calendar.current
    let now = Date()

    for (idx, item) in items.prefix(20).enumerated() {
      let enabled = item["enabled"] as? Bool ?? true
      guard enabled else { continue }
      let hour = item["hour"] as? Int ?? 20
      let minute = item["minute"] as? Int ?? 0
      let msg = item["message"] as? String ?? "Lưu 1 khoảnh khắc hôm nay nhé."

      let content = UNMutableNotificationContent()
      content.title = "Rì Cáp"
      content.body = msg
      content.sound = .default

      if skipToday {
        if let tomorrow = cal.date(byAdding: .day, value: 1, to: now) {
          var comps = cal.dateComponents([.year, .month, .day], from: tomorrow)
          comps.hour = hour
          comps.minute = minute
          let trig = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
          center.add(UNNotificationRequest(identifier: "ricap_rem_\(idx)", content: content, trigger: trig))
        }
      } else {
        var comps = DateComponents()
        comps.hour = hour
        comps.minute = minute
        let trig = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
        center.add(UNNotificationRequest(identifier: "ricap_rem_\(idx)", content: content, trigger: trig))
      }
    }
  }

  private static func rescheduleFromVault(center: UNUserNotificationCenter, skipToday: Bool) {
    let metaURL = vaultRoot().appendingPathComponent("meta/journal_state.json")
    guard let data = try? Data(contentsOf: metaURL),
          let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let settings = root["settings"] as? [String: Any],
          let items = settings["reminders"] as? [[String: Any]] else {
      return
    }
    rescheduleReminders(center: center, items: items, skipToday: skipToday)
  }

  /// Mirrors a captured vault photo (and optional Live Photo paired video) into album `2027`.
  static func mirrorToAlbum2027(imageURL: URL, liveVideoURL: URL? = nil) {
    PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
      guard status == .authorized || status == .limited else { return }
      let fetchOptions = PHFetchOptions()
      fetchOptions.predicate = NSPredicate(format: "title = %@", "2027")
      let existing = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: fetchOptions)

      PHPhotoLibrary.shared().performChanges({
        let placeholder: PHObjectPlaceholder?
        if let liveURL = liveVideoURL, FileManager.default.fileExists(atPath: liveURL.path) {
          let creation = PHAssetCreationRequest.forAsset()
          creation.addResource(with: .photo, fileURL: imageURL, options: nil)
          creation.addResource(with: .pairedVideo, fileURL: liveURL, options: nil)
          placeholder = creation.placeholderForCreatedAsset
        } else {
          placeholder = PHAssetChangeRequest.creationRequestForAssetFromImage(atFileURL: imageURL)?.placeholderForCreatedAsset
        }
        guard let ph = placeholder else { return }
        if let collection = existing.firstObject {
          PHAssetCollectionChangeRequest(for: collection)?.addAssets([ph] as NSArray)
        } else {
          let createAlbum = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: "2027")
          createAlbum.addAssets([ph] as NSArray)
        }
      }, completionHandler: nil)
    }
  }

  static func mirrorVideoToAlbum2027(videoURL: URL) {
    guard FileManager.default.fileExists(atPath: videoURL.path) else { return }
    PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
      guard status == .authorized || status == .limited else { return }
      let fetchOptions = PHFetchOptions()
      fetchOptions.predicate = NSPredicate(format: "title = %@", "2027")
      let existing = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: fetchOptions)

      PHPhotoLibrary.shared().performChanges({
        guard let ph = PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: videoURL)?.placeholderForCreatedAsset else {
          return
        }
        if let collection = existing.firstObject {
          PHAssetCollectionChangeRequest(for: collection)?.addAssets([ph] as NSArray)
        } else {
          let createAlbum = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: "2027")
          createAlbum.addAssets([ph] as NSArray)
        }
      }, completionHandler: nil)
    }
  }
}

// MARK: - Shared Fujifilm & Film CoreImage Filter Pipeline (exact 1:1 with Dart & Android)

enum DuvansiFilters {
  static func apply(to ciIn: CIImage, filterId: String) -> CIImage {
    guard filterId != "original" else { return ciIn }
    guard let filter = CIFilter(name: "CIColorMatrix") else { return ciIn }
    filter.setValue(ciIn, forKey: kCIInputImageKey)

    func vec(_ a: CGFloat, _ b: CGFloat, _ c: CGFloat, _ d: CGFloat = 0) -> CIVector {
      return CIVector(x: a, y: b, z: c, w: d)
    }
    func bias(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> CIVector {
      return CIVector(x: r / 255.0, y: g / 255.0, z: b / 255.0, w: 0)
    }

    switch filterId {
    case "fuji_classic_chrome":
      filter.setValue(vec(0.92, 0.14, -0.02), forKey: "inputRVector")
      filter.setValue(vec(0.04, 0.9, 0.06), forKey: "inputGVector")
      filter.setValue(vec(-0.02, 0.12, 0.86), forKey: "inputBVector")
      filter.setValue(bias(4, 2, 8), forKey: "inputBiasVector")
    case "fuji_velvia":
      filter.setValue(vec(1.26, -0.08, -0.04), forKey: "inputRVector")
      filter.setValue(vec(-0.06, 1.24, -0.04), forKey: "inputGVector")
      filter.setValue(vec(-0.04, -0.06, 1.28), forKey: "inputBVector")
      filter.setValue(bias(-10, -8, -6), forKey: "inputBiasVector")
    case "fuji_provia":
      filter.setValue(vec(1.08, -0.02, 0), forKey: "inputRVector")
      filter.setValue(vec(-0.01, 1.07, 0.01), forKey: "inputGVector")
      filter.setValue(vec(0, 0.02, 1.09), forKey: "inputBVector")
      filter.setValue(bias(2, 2, 4), forKey: "inputBiasVector")
    case "fuji_classic_neg":
      filter.setValue(vec(1.14, 0.06, -0.06), forKey: "inputRVector")
      filter.setValue(vec(-0.02, 1.0, 0.08), forKey: "inputGVector")
      filter.setValue(vec(-0.08, 0.14, 0.9), forKey: "inputBVector")
      filter.setValue(bias(2, -2, 6), forKey: "inputBiasVector")
    case "fuji_astia":
      filter.setValue(vec(1.1, 0.03, 0), forKey: "inputRVector")
      filter.setValue(vec(0.02, 1.04, 0.02), forKey: "inputGVector")
      filter.setValue(vec(0.02, 0.04, 1.04), forKey: "inputBVector")
      filter.setValue(bias(8, 6, 6), forKey: "inputBiasVector")
    case "fuji_eterna":
      filter.setValue(vec(0.82, 0.14, 0.06), forKey: "inputRVector")
      filter.setValue(vec(0.06, 0.86, 0.1), forKey: "inputGVector")
      filter.setValue(vec(0.04, 0.12, 0.88), forKey: "inputBVector")
      filter.setValue(bias(10, 12, 16), forKey: "inputBiasVector")
    case "fuji_acros":
      filter.setValue(vec(0.38, 0.68, 0.1), forKey: "inputRVector")
      filter.setValue(vec(0.38, 0.68, 0.1), forKey: "inputGVector")
      filter.setValue(vec(0.38, 0.68, 0.1), forKey: "inputBVector")
      filter.setValue(bias(-14, -14, -14), forKey: "inputBiasVector")
    case "fuji_nostalgic_neg":
      filter.setValue(vec(1.14, 0.1, -0.02), forKey: "inputRVector")
      filter.setValue(vec(0.04, 0.96, 0.02), forKey: "inputGVector")
      filter.setValue(vec(-0.04, 0.06, 0.82), forKey: "inputBVector")
      filter.setValue(bias(10, 6, 2), forKey: "inputBiasVector")
    case "leica_vivid":
      filter.setValue(vec(1.2, -0.06, -0.02), forKey: "inputRVector")
      filter.setValue(vec(-0.04, 1.16, -0.02), forKey: "inputGVector")
      filter.setValue(vec(-0.02, -0.04, 1.18), forKey: "inputBVector")
      filter.setValue(bias(-6, -6, -4), forKey: "inputBiasVector")
    case "leica_natural":
      filter.setValue(vec(1.05, 0.02, -0.01), forKey: "inputRVector")
      filter.setValue(vec(0.01, 1.02, 0), forKey: "inputGVector")
      filter.setValue(vec(-0.02, 0.03, 0.98), forKey: "inputBVector")
      filter.setValue(bias(0, 0, 2), forKey: "inputBiasVector")
    case "leica_mono":
      filter.setValue(vec(0.42, 0.62, 0.14), forKey: "inputRVector")
      filter.setValue(vec(0.42, 0.62, 0.14), forKey: "inputGVector")
      filter.setValue(vec(0.42, 0.62, 0.14), forKey: "inputBVector")
      filter.setValue(bias(-22, -22, -22), forKey: "inputBiasVector")
    case "leica_brass":
      filter.setValue(vec(1.12, 0.08, -0.04), forKey: "inputRVector")
      filter.setValue(vec(0.04, 1.02, -0.02), forKey: "inputGVector")
      filter.setValue(vec(-0.04, 0.02, 0.82), forKey: "inputBVector")
      filter.setValue(bias(6, 2, -6), forKey: "inputBiasVector")
    case "ricoh_positive":
      filter.setValue(vec(1.18, 0.04, -0.08), forKey: "inputRVector")
      filter.setValue(vec(-0.02, 1.12, 0.02), forKey: "inputGVector")
      filter.setValue(vec(-0.06, 0.08, 1.02), forKey: "inputBVector")
      filter.setValue(bias(-10, -6, -8), forKey: "inputBiasVector")
    case "ricoh_hibw":
      filter.setValue(vec(0.46, 0.72, 0.16), forKey: "inputRVector")
      filter.setValue(vec(0.46, 0.72, 0.16), forKey: "inputGVector")
      filter.setValue(vec(0.46, 0.72, 0.16), forKey: "inputBVector")
      filter.setValue(bias(-36, -36, -36), forKey: "inputBiasVector")
    case "ricoh_retro":
      filter.setValue(vec(0.92, 0.08, 0.02), forKey: "inputRVector")
      filter.setValue(vec(0.04, 1.08, 0.04), forKey: "inputGVector")
      filter.setValue(vec(0.02, 0.08, 0.88), forKey: "inputBVector")
      filter.setValue(bias(4, 8, 2), forKey: "inputBiasVector")
    case "sony_fl":
      filter.setValue(vec(1.06, 0.04, -0.04), forKey: "inputRVector")
      filter.setValue(vec(-0.02, 1.04, 0.04), forKey: "inputGVector")
      filter.setValue(vec(-0.04, 0.06, 1.1), forKey: "inputBVector")
      filter.setValue(bias(6, 4, 10), forKey: "inputBiasVector")
    case "sony_in":
      filter.setValue(vec(0.92, 0.1, 0.04), forKey: "inputRVector")
      filter.setValue(vec(0.04, 0.9, 0.06), forKey: "inputGVector")
      filter.setValue(vec(0.02, 0.08, 0.88), forKey: "inputBVector")
      filter.setValue(bias(14, 14, 18), forKey: "inputBiasVector")
    case "sony_nt":
      filter.setValue(vec(0.96, 0.05, 0.02), forKey: "inputRVector")
      filter.setValue(vec(0.02, 0.98, 0.02), forKey: "inputGVector")
      filter.setValue(vec(0.02, 0.04, 0.96), forKey: "inputBVector")
      filter.setValue(bias(4, 4, 6), forKey: "inputBiasVector")
    case "kodak_gold":
      filter.setValue(vec(1.16, 0.08, 0), forKey: "inputRVector")
      filter.setValue(vec(0.04, 1.06, -0.02), forKey: "inputGVector")
      filter.setValue(vec(-0.02, 0.04, 0.8), forKey: "inputBVector")
      filter.setValue(bias(8, 4, -8), forKey: "inputBiasVector")
    case "kodak_portra":
      filter.setValue(vec(1.08, 0.06, 0.02), forKey: "inputRVector")
      filter.setValue(vec(0.02, 1.02, 0.02), forKey: "inputGVector")
      filter.setValue(vec(0, 0.04, 0.92), forKey: "inputBVector")
      filter.setValue(bias(10, 8, 6), forKey: "inputBiasVector")
    case "kodak_ektar":
      filter.setValue(vec(1.24, -0.06, -0.04), forKey: "inputRVector")
      filter.setValue(vec(-0.04, 1.16, -0.02), forKey: "inputGVector")
      filter.setValue(vec(-0.04, -0.04, 1.22), forKey: "inputBVector")
      filter.setValue(bias(-8, -6, -4), forKey: "inputBiasVector")
    case "kodak_trix":
      filter.setValue(vec(0.36, 0.62, 0.14), forKey: "inputRVector")
      filter.setValue(vec(0.36, 0.62, 0.14), forKey: "inputGVector")
      filter.setValue(vec(0.36, 0.62, 0.14), forKey: "inputBVector")
      filter.setValue(bias(-10, -10, -10), forKey: "inputBiasVector")
    case "nikon_rich":
      filter.setValue(vec(1.14, 0.04, -0.02), forKey: "inputRVector")
      filter.setValue(vec(0.02, 1.08, 0), forKey: "inputGVector")
      filter.setValue(vec(-0.04, 0.02, 0.94), forKey: "inputBVector")
      filter.setValue(bias(4, 2, -4), forKey: "inputBiasVector")
    case "nikon_bleach":
      filter.setValue(vec(0.78, 0.28, 0.1), forKey: "inputRVector")
      filter.setValue(vec(0.22, 0.82, 0.12), forKey: "inputGVector")
      filter.setValue(vec(0.2, 0.26, 0.72), forKey: "inputBVector")
      filter.setValue(bias(-16, -16, -14), forKey: "inputBiasVector")
    case "hasselblad_hncs":
      filter.setValue(vec(1.06, 0.02, -0.01), forKey: "inputRVector")
      filter.setValue(vec(0.01, 1.04, 0.01), forKey: "inputGVector")
      filter.setValue(vec(-0.01, 0.02, 1.05), forKey: "inputBVector")
      filter.setValue(bias(3, 2, 3), forKey: "inputBiasVector")
    case "cine_teal":
      filter.setValue(vec(1.18, 0.04, -0.08), forKey: "inputRVector")
      filter.setValue(vec(0.02, 1.0, 0.06), forKey: "inputGVector")
      filter.setValue(vec(-0.1, 0.14, 1.16), forKey: "inputBVector")
      filter.setValue(bias(4, 2, 10), forKey: "inputBiasVector")
    case "warm":
      filter.setValue(vec(1.12, 0.04, 0), forKey: "inputRVector")
      filter.setValue(vec(0.02, 1.04, 0), forKey: "inputGVector")
      filter.setValue(vec(0, 0, 0.88), forKey: "inputBVector")
      filter.setValue(bias(12, 6, -6), forKey: "inputBiasVector")
    case "vintage":
      filter.setValue(vec(0.95, 0.12, 0.05), forKey: "inputRVector")
      filter.setValue(vec(0.06, 0.9, 0.04), forKey: "inputGVector")
      filter.setValue(vec(0.02, 0.08, 0.78), forKey: "inputBVector")
      filter.setValue(bias(18, 14, 10), forKey: "inputBiasVector")
    case "cool":
      filter.setValue(vec(0.9, 0, 0.04), forKey: "inputRVector")
      filter.setValue(vec(0, 1.02, 0.06), forKey: "inputGVector")
      filter.setValue(vec(0, 0.06, 1.14), forKey: "inputBVector")
      filter.setValue(bias(-4, 4, 12), forKey: "inputBiasVector")
    case "rosy":
      filter.setValue(vec(1.12, 0.04, 0.06), forKey: "inputRVector")
      filter.setValue(vec(0, 0.96, 0.04), forKey: "inputGVector")
      filter.setValue(vec(0.04, 0, 1.08), forKey: "inputBVector")
      filter.setValue(bias(10, 4, 10), forKey: "inputBiasVector")
    default:
      return ciIn
    }
    return filter.outputImage ?? ciIn
  }
}

// MARK: - Native AVFoundation Camera View (GPU Metal live filters + Live Photo + Video + 10x zoom)

final class CameraViewHolder {
  static weak var activeView: DuvansiCameraView?
}

final class DuvansiCameraViewFactory: NSObject, FlutterPlatformViewFactory {
  func create(
    withFrame frame: CGRect,
    viewIdentifier viewId: Int64,
    arguments args: Any?
  ) -> FlutterPlatformView {
    let view = DuvansiCameraView(frame: frame)
    CameraViewHolder.activeView = view
    return view
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    return FlutterStandardMessageCodec.sharedInstance()
  }
}

final class CameraContainerView: UIView {
  var previewLayer: AVCaptureVideoPreviewLayer?
  var metalView: MTKView?
  private let sizeLock = NSLock()
  private var _cachedDrawableSize: CGSize = .zero

  var cachedDrawableSize: CGSize {
    sizeLock.lock()
    defer { sizeLock.unlock() }
    return _cachedDrawableSize
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    previewLayer?.frame = bounds
    metalView?.frame = bounds
    if let mtk = metalView {
      let ds = mtk.drawableSize
      sizeLock.lock()
      _cachedDrawableSize = ds
      sizeLock.unlock()
    }
  }
}

final class DuvansiCameraView: NSObject, FlutterPlatformView,
  AVCapturePhotoCaptureDelegate,
  AVCaptureVideoDataOutputSampleBufferDelegate,
  AVCaptureFileOutputRecordingDelegate {
  private let container: CameraContainerView
  private let session = AVCaptureSession()
  private let photoOutput = AVCapturePhotoOutput()
  private let videoDataOutput = AVCaptureVideoDataOutput()
  private let movieOutput = AVCaptureMovieFileOutput()
  private let sessionQueue = DispatchQueue(label: "com.duvansi.camera.session")
  private let videoQueue = DispatchQueue(label: "com.duvansi.camera.video")

  private let metalDevice: MTLDevice?
  private let commandQueue: MTLCommandQueue?
  private let ciContext: CIContext

  private var currentDevice: AVCaptureDevice?
  private var currentInput: AVCaptureDeviceInput?
  private var audioInput: AVCaptureDeviceInput?
  private var position: AVCaptureDevice.Position = .back
  private var flashMode: AVCaptureDevice.FlashMode = .auto
  private var qualityHigh = true
  private var pendingZoom: CGFloat = 1.0
  private var pendingEv: Float = 0.0
  private var activeMode: String = "photo"
  private var livePhotoEnabled = false
  private var isConfigured = false

  private let filterLock = NSLock()
  private var _activeFilterId: String = "original"
  private var activeFilterId: String {
    get {
      filterLock.lock()
      defer { filterLock.unlock() }
      return _activeFilterId
    }
    set {
      filterLock.lock()
      _activeFilterId = newValue
      filterLock.unlock()
    }
  }

  // Photo + Live Photo coordination
  private let captureLock = NSLock()
  private var pendingOrigURL: URL?
  private var pendingThumbURL: URL?
  private var pendingLiveMovURL: URL?
  private var pendingTempLiveMovURL: URL?
  private var pendingLivePhotoError: String?
  private var pendingFilterId: String = "original"
  private var pendingMirrorLive = false
  private var expectingLiveMovie = false
  private var photoStillDone = false
  private var liveMovieDone = false
  private var assembledMeta: [String: Any]?
  private var onCaptureSuccess: (([String: Any]) -> Void)?
  private var onCaptureError: ((String) -> Void)?

  // Video recording state
  private var pendingVideoURL: URL?
  private var pendingVideoThumbURL: URL?
  private var pendingVideoFilterId: String = "original"
  private var pendingVideoMirror = false
  private var videoStartTime: Date?
  private var onVideoStopCallback: (([String: Any]?) -> Void)?

  init(frame: CGRect) {
    self.container = CameraContainerView(frame: frame)
    let dev = MTLCreateSystemDefaultDevice()
    self.metalDevice = dev
    self.commandQueue = dev?.makeCommandQueue()
    if let dev = dev {
      self.ciContext = CIContext(mtlDevice: dev, options: [.cacheIntermediates: false])
    } else {
      self.ciContext = CIContext()
    }
    super.init()
    self.container.backgroundColor = .black

    if let dev = dev {
      let mtk = MTKView(frame: container.bounds, device: dev)
      mtk.framebufferOnly = false
      mtk.isPaused = true
      mtk.enableSetNeedsDisplay = false
      mtk.colorPixelFormat = .bgra8Unorm
      mtk.backgroundColor = .black
      mtk.contentMode = .scaleAspectFill
      mtk.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      container.addSubview(mtk)
      container.metalView = mtk
    } else {
      let previewLayer = AVCaptureVideoPreviewLayer(session: session)
      previewLayer.videoGravity = .resizeAspectFill
      previewLayer.frame = container.bounds
      container.layer.addSublayer(previewLayer)
      container.previewLayer = previewLayer
    }

    configureAndStart()
  }

  func view() -> UIView {
    return container
  }

  deinit {
    let s = session
    let v = videoDataOutput
    v.setSampleBufferDelegate(nil, queue: nil)
    sessionQueue.async {
      if s.isRunning {
        s.stopRunning()
      }
    }
  }

  private func configureAudioSessionForCapture() {
    let audioSession = AVAudioSession.sharedInstance()
    do {
      try audioSession.setCategory(
        .playAndRecord,
        mode: .videoRecording,
        options: [.defaultToSpeaker, .allowBluetooth, .mixWithOthers]
      )
      try audioSession.setActive(true)
    } catch {
      try? audioSession.setCategory(.playAndRecord, options: [.defaultToSpeaker, .mixWithOthers])
      try? audioSession.setActive(true)
    }
  }

  private func applyMaxPhotoDimensionsOnQueue(for device: AVCaptureDevice) {
    if #available(iOS 16.0, *) {
      let supported = device.activeFormat.supportedMaxPhotoDimensions
      // Prefer highest 12MP-class dimensions so iPhone 14 Pro Max Live Photo works reliably without 48MP pipeline conflict
      let twelveMp = supported
        .filter { Int($0.width) * Int($0.height) <= 13_000_000 }
        .max(by: { Int($0.width) * Int($0.height) < Int($1.width) * Int($1.height) })
      if let dims = twelveMp ?? supported.first {
        self.photoOutput.maxPhotoDimensions = dims
      }
    }
  }

  private func ensureLivePhotoReadyOnQueue() {
    guard self.activeMode == "photo" else { return }
    if self.session.outputs.contains(self.movieOutput) {
      self.session.beginConfiguration()
      self.session.removeOutput(self.movieOutput)
      if self.photoOutput.isLivePhotoCaptureSupported {
        self.photoOutput.isLivePhotoCaptureEnabled = true
      }
      self.syncConnection(self.photoOutput.connection(with: .video))
      self.syncConnection(self.videoDataOutput.connection(with: .video))
      self.session.commitConfiguration()
      return
    }
    if self.photoOutput.isLivePhotoCaptureSupported && !self.photoOutput.isLivePhotoCaptureEnabled {
      self.session.beginConfiguration()
      self.photoOutput.isLivePhotoCaptureEnabled = true
      self.syncConnection(self.photoOutput.connection(with: .video))
      self.session.commitConfiguration()
    }
  }

  func configureAndStart() {
    guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized else { return }
    sessionQueue.async { [weak self] in
      guard let self = self else { return }
      self.configureAudioSessionForCapture()
      if self.isConfigured {
        if !self.session.isRunning {
          self.session.startRunning()
        }
        self.applyEvOnQueue(self.pendingEv)
        return
      }
      self.session.beginConfiguration()
      self.session.sessionPreset = .photo
      self.session.automaticallyConfiguresCaptureDeviceForWideColor = true

      guard let device = self.bestDevice(for: self.position),
            let input = try? AVCaptureDeviceInput(device: device),
            self.session.canAddInput(input) else {
        self.session.commitConfiguration()
        return
      }
      self.session.addInput(input)
      self.currentDevice = device
      self.currentInput = input

      if AVCaptureDevice.authorizationStatus(for: .audio) == .authorized,
         let audioDev = AVCaptureDevice.default(for: .audio),
         let aInput = try? AVCaptureDeviceInput(device: audioDev),
         self.session.canAddInput(aInput) {
        self.session.addInput(aInput)
        self.audioInput = aInput
      }

      if self.session.canAddOutput(self.photoOutput) {
        self.session.addOutput(self.photoOutput)
        self.photoOutput.maxPhotoQualityPrioritization = .quality
        self.applyMaxPhotoDimensionsOnQueue(for: device)
        // Enable native Apple Live Photo (requires movieOutput NOT to be attached in photo mode)
        if self.activeMode == "photo", self.photoOutput.isLivePhotoCaptureSupported {
          self.photoOutput.isLivePhotoCaptureEnabled = true
        }
        self.syncConnection(self.photoOutput.connection(with: .video))
      }

      self.videoDataOutput.alwaysDiscardsLateVideoFrames = true
      self.videoDataOutput.videoSettings = [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
      ]
      if self.session.canAddOutput(self.videoDataOutput) {
        self.session.addOutput(self.videoDataOutput)
        self.videoDataOutput.setSampleBufferDelegate(self, queue: self.videoQueue)
        self.syncConnection(self.videoDataOutput.connection(with: .video))
      }

      // Attach movieOutput ONLY when user switches to Video mode so Live Photo works reliably
      if self.activeMode == "video", self.session.canAddOutput(self.movieOutput) {
        self.session.addOutput(self.movieOutput)
        self.syncConnection(self.movieOutput.connection(with: .video))
      }

      self.session.commitConfiguration()
      self.isConfigured = true
      self.session.startRunning()
      self.applyZoomOnQueue(self.position == .front ? 1.0 : self.pendingZoom, animated: false)
      self.applyEvOnQueue(self.pendingEv)
    }
  }

  private func syncConnection(_ conn: AVCaptureConnection?) {
    guard let conn = conn else { return }
    if conn.isVideoOrientationSupported {
      conn.videoOrientation = .portrait
    }
    if conn.isVideoMirroringSupported {
      conn.automaticallyAdjustsVideoMirroring = false
      conn.isVideoMirrored = (self.position == .front)
    }
  }

  func ensureAudioInputIfAuthorized() {
    sessionQueue.async { [weak self] in
      guard let self = self, self.isConfigured, self.audioInput == nil else { return }
      guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized,
            let audioDev = AVCaptureDevice.default(for: .audio),
            let aInput = try? AVCaptureDeviceInput(device: audioDev) else { return }
      self.session.beginConfiguration()
      if self.session.canAddInput(aInput) {
        self.session.addInput(aInput)
        self.audioInput = aInput
      }
      self.session.commitConfiguration()
    }
  }

  private func bestDevice(for position: AVCaptureDevice.Position) -> AVCaptureDevice? {
    if position == .back {
      let types: [AVCaptureDevice.DeviceType] = [
        .builtInTripleCamera,
        .builtInDualWideCamera,
        .builtInDualCamera,
        .builtInWideAngleCamera,
      ]
      let discovery = AVCaptureDevice.DiscoverySession(deviceTypes: types, mediaType: .video, position: .back)
      return discovery.devices.first
    } else {
      return AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
    }
  }

  func setZoomRatio(_ ratio: CGFloat) {
    pendingZoom = ratio
    sessionQueue.async { [weak self] in
      self?.applyZoomOnQueue(ratio, animated: true)
    }
  }

  private func applyZoomOnQueue(_ ratio: CGFloat, animated: Bool) {
    guard let device = currentDevice else { return }
    var targetFactor = ratio
    if let firstSwitch = device.virtualDeviceSwitchOverVideoZoomFactors.first {
      targetFactor = ratio * CGFloat(truncating: firstSwitch)
    }
    let clamped = max(device.minAvailableVideoZoomFactor, min(targetFactor, device.maxAvailableVideoZoomFactor))
    do {
      try device.lockForConfiguration()
      if animated && abs(device.videoZoomFactor - clamped) > 0.05 {
        device.ramp(toVideoZoomFactor: clamped, withRate: 18.0)
      } else {
        device.cancelVideoZoomRamp()
        device.videoZoomFactor = clamped
      }
      device.unlockForConfiguration()
    } catch {}
  }

  func setEvBias(_ ev: Float) {
    pendingEv = ev
    sessionQueue.async { [weak self] in
      self?.applyEvOnQueue(ev)
    }
  }

  private func applyEvOnQueue(_ ev: Float) {
    guard let device = currentDevice else { return }
    let clamped = max(device.minExposureTargetBias, min(ev, device.maxExposureTargetBias))
    do {
      try device.lockForConfiguration()
      device.setExposureTargetBias(clamped, completionHandler: nil)
      device.unlockForConfiguration()
    } catch {}
  }

  func setFlash(_ mode: String) {
    switch mode.lowercased() {
    case "on": flashMode = .on
    case "off": flashMode = .off
    default: flashMode = .auto
    }
  }

  func setFilter(_ filterId: String) {
    activeFilterId = filterId
  }

  func setLivePhoto(_ enabled: Bool) {
    livePhotoEnabled = enabled
    sessionQueue.async { [weak self] in
      guard let self = self, self.isConfigured, self.activeMode == "photo" else { return }
      if enabled {
        self.configureAudioSessionForCapture()
        self.ensureLivePhotoReadyOnQueue()
      }
    }
  }

  func setMode(_ mode: String) {
    guard mode != activeMode else { return }
    activeMode = mode
    sessionQueue.async { [weak self] in
      guard let self = self, self.isConfigured, !self.movieOutput.isRecording else { return }
      self.configureAudioSessionForCapture()
      self.session.beginConfiguration()
      if mode == "video" {
        if self.photoOutput.isLivePhotoCaptureEnabled {
          self.photoOutput.isLivePhotoCaptureEnabled = false
        }
        if self.session.canSetSessionPreset(.hd1920x1080) {
          self.session.sessionPreset = .hd1920x1080
        } else if self.session.canSetSessionPreset(.high) {
          self.session.sessionPreset = .high
        }
        if !self.session.outputs.contains(self.movieOutput), self.session.canAddOutput(self.movieOutput) {
          self.session.addOutput(self.movieOutput)
        }
      } else {
        if self.session.outputs.contains(self.movieOutput) {
          self.session.removeOutput(self.movieOutput)
        }
        if self.session.canSetSessionPreset(.photo) {
          self.session.sessionPreset = .photo
        }
        if let device = self.currentDevice {
          self.applyMaxPhotoDimensionsOnQueue(for: device)
        }
        if self.photoOutput.isLivePhotoCaptureSupported {
          self.photoOutput.isLivePhotoCaptureEnabled = true
        }
      }
      self.syncConnection(self.photoOutput.connection(with: .video))
      self.syncConnection(self.videoDataOutput.connection(with: .video))
      self.syncConnection(self.movieOutput.connection(with: .video))
      self.session.commitConfiguration()
      self.applyZoomOnQueue(self.position == .front ? 1.0 : self.pendingZoom, animated: false)
      self.applyEvOnQueue(self.pendingEv)
    }
  }

  func setConfig(aspectRatio: String, qualityHigh: Bool) {
    self.qualityHigh = qualityHigh
    _ = aspectRatio
  }

  func setFacing(front: Bool) {
    let target: AVCaptureDevice.Position = front ? .front : .back
    if target == position { return }
    switchFacing()
  }

  func switchFacing() {
    position = (position == .back) ? .front : .back
    sessionQueue.async { [weak self] in
      guard let self = self, !self.movieOutput.isRecording else { return }
      self.session.beginConfiguration()
      if let oldInput = self.currentInput {
        self.session.removeInput(oldInput)
      }
      if let device = self.bestDevice(for: self.position),
         let input = try? AVCaptureDeviceInput(device: device),
         self.session.canAddInput(input) {
        self.session.addInput(input)
        self.currentDevice = device
        self.currentInput = input
        if self.activeMode == "photo" {
          self.applyMaxPhotoDimensionsOnQueue(for: device)
        }
      }
      if self.activeMode == "photo", self.photoOutput.isLivePhotoCaptureSupported {
        self.photoOutput.isLivePhotoCaptureEnabled = true
      }
      self.syncConnection(self.photoOutput.connection(with: .video))
      self.syncConnection(self.videoDataOutput.connection(with: .video))
      self.syncConnection(self.movieOutput.connection(with: .video))
      self.session.commitConfiguration()
      self.applyZoomOnQueue(self.position == .front ? 1.0 : self.pendingZoom, animated: false)
      self.applyEvOnQueue(self.pendingEv)
    }
  }

  func focusAt(nx: CGFloat, ny: CGFloat, lock: Bool) {
    let point: CGPoint
    if let previewLayer = container.previewLayer {
      point = previewLayer.captureDevicePointConverted(
        fromLayerPoint: CGPoint(x: nx * container.bounds.width, y: ny * container.bounds.height)
      )
    } else {
      // Portrait orientation mapping for MTKView preview
      point = position == .front
        ? CGPoint(x: ny, y: nx)
        : CGPoint(x: ny, y: 1.0 - nx)
    }
    sessionQueue.async { [weak self] in
      guard let device = self?.currentDevice else { return }
      do {
        try device.lockForConfiguration()
        if device.isFocusPointOfInterestSupported {
          device.focusPointOfInterest = point
          device.focusMode = lock ? .locked : .autoFocus
        }
        if device.isExposurePointOfInterestSupported {
          device.exposurePointOfInterest = point
          device.exposureMode = lock ? .locked : .continuousAutoExposure
        }
        device.unlockForConfiguration()
      } catch {}
    }
  }

  // MARK: - Live GPU-Filtered Viewfinder Rendering (fixes iOS live filters!)

  func captureOutput(
    _ output: AVCaptureOutput,
    didOutput sampleBuffer: CMSampleBuffer,
    from connection: AVCaptureConnection
  ) {
    guard let mtk = container.metalView,
          let cmdQueue = commandQueue,
          let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
      return
    }
    let cached = container.cachedDrawableSize
    let dw = cached.width
    let dh = cached.height
    guard dw > 1, dh > 1 else { return }

    autoreleasepool {
      guard let drawable = mtk.currentDrawable,
            let cmdBuffer = cmdQueue.makeCommandBuffer() else { return }
      let tw = CGFloat(drawable.texture.width)
      let th = CGFloat(drawable.texture.height)
      guard tw > 1, th > 1 else { return }

      var ciImage = CIImage(cvPixelBuffer: pixelBuffer)
      ciImage = DuvansiFilters.apply(to: ciImage, filterId: activeFilterId)

      let extent = ciImage.extent
      guard extent.width > 0, extent.height > 0 else { return }

      // Aspect-fill crop to fit MTKView drawable cleanly
      let scale = max(tw / extent.width, th / extent.height)
      let scaled = ciImage.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
      let offsetX = (scaled.extent.width - tw) * 0.5 + scaled.extent.origin.x
      let offsetY = (scaled.extent.height - th) * 0.5 + scaled.extent.origin.y
      let cropped = scaled
        .cropped(to: CGRect(x: offsetX, y: offsetY, width: tw, height: th))
        .transformed(by: CGAffineTransform(translationX: -offsetX, y: -offsetY))

      let dest = CIRenderDestination(
        width: drawable.texture.width,
        height: drawable.texture.height,
        pixelFormat: .bgra8Unorm,
        commandBuffer: cmdBuffer,
        mtlTextureProvider: { drawable.texture }
      )
      _ = try? ciContext.startTask(toRender: cropped, to: dest)
      cmdBuffer.present(drawable)
      cmdBuffer.commit()
    }
  }

  // MARK: - Photo + Live Photo Capture

  func capturePhoto(
    to origURL: URL,
    thumbURL: URL,
    liveMovURL: URL?,
    filterId: String,
    onSuccess: @escaping ([String: Any]) -> Void,
    onError: @escaping (String) -> Void
  ) {
    guard isConfigured else {
      onError("CAMERA_NOT_READY")
      return
    }
    let requestLive = (liveMovURL != nil)
    let tempMovURL = requestLive
      ? FileManager.default.temporaryDirectory.appendingPathComponent("ricap_live_\(UUID().uuidString).mov")
      : nil

    captureLock.lock()
    pendingOrigURL = origURL
    pendingThumbURL = thumbURL
    pendingLiveMovURL = liveMovURL
    pendingTempLiveMovURL = tempMovURL
    pendingLivePhotoError = nil
    pendingFilterId = filterId
    expectingLiveMovie = requestLive
    photoStillDone = false
    liveMovieDone = !requestLive
    assembledMeta = nil
    onCaptureSuccess = onSuccess
    onCaptureError = onError
    captureLock.unlock()

    sessionQueue.async { [weak self] in
      guard let self = self else { return }
      if requestLive {
        self.configureAudioSessionForCapture()
        self.ensureLivePhotoReadyOnQueue()
      }
      self.syncConnection(self.photoOutput.connection(with: .video))
      let settings: AVCapturePhotoSettings
      if self.photoOutput.availablePhotoCodecTypes.contains(.jpeg) {
        settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
      } else {
        settings = AVCapturePhotoSettings()
      }
      settings.photoQualityPrioritization = self.photoOutput.maxPhotoQualityPrioritization
      if self.photoOutput.supportedFlashModes.contains(self.flashMode) {
        settings.flashMode = self.flashMode
      }

      let supported = self.photoOutput.isLivePhotoCaptureSupported
      let enabled = self.photoOutput.isLivePhotoCaptureEnabled
      let suspended = self.photoOutput.isLivePhotoCaptureSuspended

      if requestLive,
         enabled,
         !suspended,
         let tempURL = tempMovURL {
        try? FileManager.default.removeItem(at: tempURL)
        settings.livePhotoMovieFileURL = tempURL
        if let codec = self.photoOutput.availableLivePhotoVideoCodecTypes.first {
          settings.livePhotoVideoCodecType = codec
        }
        self.captureLock.lock()
        var meta = self.assembledMeta ?? [:]
        meta["livePhotoSupported"] = supported
        meta["livePhotoEnabled"] = enabled
        self.assembledMeta = meta
        self.captureLock.unlock()
      } else if requestLive {
        let reason: String
        if !supported {
          reason = "Thiết bị/ống kính hiện tại không hỗ trợ Live Photo"
        } else if !enabled {
          reason = "Live Photo chưa bật được trên phiên camera"
        } else if suspended {
          reason = "Live Photo đang tạm dừng"
        } else {
          reason = "Không tạo được tệp tạm Live Photo"
        }
        self.captureLock.lock()
        var meta = self.assembledMeta ?? [:]
        meta["livePhotoSupported"] = supported
        meta["livePhotoEnabled"] = enabled
        meta["livePhotoError"] = reason
        self.assembledMeta = meta
        self.expectingLiveMovie = false
        self.liveMovieDone = true
        self.captureLock.unlock()
      }
      self.photoOutput.capturePhoto(with: settings, delegate: self)
    }
  }

  private func finishIfReady() {
    captureLock.lock()
    let ready = photoStillDone && liveMovieDone
    var meta = assembledMeta
    if let err = pendingLivePhotoError, meta != nil {
      meta?["livePhotoError"] = err
    }
    let cb = ready ? onCaptureSuccess : nil
    if ready {
      onCaptureSuccess = nil
      onCaptureError = nil
    }
    captureLock.unlock()
    if let cb = cb, let meta = meta {
      cb(meta)
    }
  }

  func photoOutput(
    _ output: AVCapturePhotoOutput,
    didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings,
    error: Error?
  ) {
    captureLock.lock()
    let stillWaitingLive = expectingLiveMovie && !liveMovieDone && resolvedSettings.livePhotoMovieDimensions.width == 0
    if stillWaitingLive {
      if let err = error {
        pendingLivePhotoError = err.localizedDescription
      } else if pendingLivePhotoError == nil {
        pendingLivePhotoError = "iOS không tạo video Live cho lần chụp này"
      }
      liveMovieDone = true
    }
    captureLock.unlock()
    if stillWaitingLive {
      finishIfReady()
    }
  }

  func photoOutput(
    _ output: AVCapturePhotoOutput,
    didFinishProcessingPhoto photo: AVCapturePhoto,
    error: Error?
  ) {
    if let error = error {
      captureLock.lock()
      let errCb = onCaptureError
      onCaptureError = nil
      onCaptureSuccess = nil
      captureLock.unlock()
      errCb?(error.localizedDescription)
      return
    }
    captureLock.lock()
    let origURL = pendingOrigURL
    let thumbURL = pendingThumbURL
    let filterId = pendingFilterId
    let high = qualityHigh
    captureLock.unlock()

    guard let rawData = photo.fileDataRepresentation(),
          let origURL = origURL,
          let thumbURL = thumbURL else {
      captureLock.lock()
      let errCb = onCaptureError
      onCaptureError = nil
      onCaptureSuccess = nil
      captureLock.unlock()
      errCb?("EMPTY_PHOTO_DATA")
      return
    }

    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
      do {
        try FileManager.default.createDirectory(at: origURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: thumbURL.deletingLastPathComponent(), withIntermediateDirectories: true)

        var outputImage = UIImage(data: rawData)
        if let img = outputImage {
          outputImage = self?.normalizeOrientation(img) ?? img
        }
        if filterId != "original", let img = outputImage, let ciIn = CIImage(image: img) {
          let filteredCI = DuvansiFilters.apply(to: ciIn, filterId: filterId)
          if let cg = self?.ciContext.createCGImage(filteredCI, from: filteredCI.extent) {
            outputImage = UIImage(cgImage: cg)
          }
        }

        guard let finalImg = outputImage,
              let jpegData = finalImg.jpegData(compressionQuality: high ? 0.95 : 0.84) else {
          self?.captureLock.lock()
          let errCb = self?.onCaptureError
          self?.onCaptureError = nil
          self?.onCaptureSuccess = nil
          self?.captureLock.unlock()
          errCb?("ENCODE_FAILED")
          return
        }
        try jpegData.write(to: origURL, options: .atomic)

        let targetW: CGFloat = 480
        let scale = targetW / max(1, finalImg.size.width)
        let thumbSize = CGSize(width: targetW, height: max(1, finalImg.size.height * scale))
        let renderer = UIGraphicsImageRenderer(size: thumbSize)
        let thumbImg = renderer.image { _ in
          finalImg.draw(in: CGRect(origin: .zero, size: thumbSize))
        }
        if let thumbData = thumbImg.jpegData(compressionQuality: 0.82) {
          try thumbData.write(to: thumbURL, options: .atomic)
        }

        let digest = SHA256.hash(data: jpegData)
        let shaHex = digest.map { String(format: "%02x", $0) }.joined().prefix(16)

        var iso = 80
        var shutterStr = "1/120"
        if let exif = photo.metadata[kCGImagePropertyExifDictionary as String] as? [String: Any] {
          if let isoArr = exif[kCGImagePropertyExifISOSpeedRatings as String] as? [Int], let firstIso = isoArr.first {
            iso = firstIso
          }
          if let exp = exif[kCGImagePropertyExifExposureTime as String] as? Double, exp > 0 {
            shutterStr = exp < 1.0 ? "1/\(Int(round(1.0 / exp)))" : String(format: "%.1fs", exp)
          }
        }

        self?.captureLock.lock()
        var meta: [String: Any] = self?.assembledMeta ?? [:]
        meta["path"] = origURL.path
        meta["thumbPath"] = thumbURL.path
        meta["width"] = Int(finalImg.size.width)
        meta["height"] = Int(finalImg.size.height)
        meta["sizeBytes"] = jpegData.count
        meta["sha256"] = String(shaHex)
        meta["iso"] = iso
        meta["shutterSpeed"] = shutterStr
        self?.assembledMeta = meta
        self?.photoStillDone = true
        self?.captureLock.unlock()

        self?.finishIfReady()
      } catch {
        self?.captureLock.lock()
        let errCb = self?.onCaptureError
        self?.onCaptureError = nil
        self?.onCaptureSuccess = nil
        self?.captureLock.unlock()
        errCb?(error.localizedDescription)
      }
    }
  }

  func photoOutput(
    _ output: AVCapturePhotoOutput,
    didFinishProcessingLivePhotoToMovieFileAt outputFileURL: URL,
    duration: CMTime,
    photoDisplayTime: CMTime,
    resolvedSettings: AVCaptureResolvedPhotoSettings,
    error: Error?
  ) {
    captureLock.lock()
    let filterId = pendingFilterId
    let destURL = pendingLiveMovURL ?? outputFileURL
    captureLock.unlock()

    let exists = (error == nil) && FileManager.default.fileExists(atPath: outputFileURL.path)
    if !exists {
      captureLock.lock()
      pendingLivePhotoError = error?.localizedDescription ?? "LIVE_FILE_MISSING"
      liveMovieDone = true
      captureLock.unlock()
      try? FileManager.default.removeItem(at: outputFileURL)
      finishIfReady()
      return
    }

    try? FileManager.default.createDirectory(at: destURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? FileManager.default.removeItem(at: destURL)

    let commitOriginal = { [weak self] in
      var finalPath = outputFileURL.path
      if outputFileURL != destURL {
        do {
          try FileManager.default.moveItem(at: outputFileURL, to: destURL)
          finalPath = destURL.path
        } catch {
          do {
            try FileManager.default.copyItem(at: outputFileURL, to: destURL)
            try? FileManager.default.removeItem(at: outputFileURL)
            finalPath = destURL.path
          } catch {}
        }
      }
      self?.captureLock.lock()
      var meta = self?.assembledMeta ?? [:]
      meta["liveVideoPath"] = finalPath
      self?.assembledMeta = meta
      self?.liveMovieDone = true
      self?.captureLock.unlock()
      self?.finishIfReady()
    }

    if filterId == "original" {
      commitOriginal()
    } else {
      exportFilteredVideo(inputURL: outputFileURL, outputURL: destURL, filterId: filterId) { [weak self] finalURL in
        let size = ((try? FileManager.default.attributesOfItem(atPath: finalURL.path)[.size]) as? NSNumber)?.intValue ?? 0
        if size > 0 && finalURL == destURL {
          try? FileManager.default.removeItem(at: outputFileURL)
          self?.captureLock.lock()
          var meta = self?.assembledMeta ?? [:]
          meta["liveVideoPath"] = destURL.path
          self?.assembledMeta = meta
          self?.liveMovieDone = true
          self?.captureLock.unlock()
          self?.finishIfReady()
        } else {
          commitOriginal()
        }
      }
    }
  }

  // MARK: - Video Recording

  func startVideoRecording(
    to videoURL: URL,
    thumbURL: URL,
    filterId: String,
    mirrorToAlbum: Bool
  ) -> Bool {
    guard isConfigured, !movieOutput.isRecording else { return false }
    try? FileManager.default.createDirectory(at: videoURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? FileManager.default.createDirectory(at: thumbURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? FileManager.default.removeItem(at: videoURL)

    pendingVideoURL = videoURL
    pendingVideoThumbURL = thumbURL
    pendingVideoFilterId = filterId
    pendingVideoMirror = mirrorToAlbum
    videoStartTime = Date()

    sessionQueue.async { [weak self] in
      guard let self = self else { return }
      if let conn = self.movieOutput.connection(with: .video) {
        if conn.isVideoOrientationSupported { conn.videoOrientation = .portrait }
        if conn.isVideoMirroringSupported { conn.isVideoMirrored = (self.position == .front) }
      }
      self.movieOutput.startRecording(to: videoURL, recordingDelegate: self)
    }
    return true
  }

  func stopVideoRecording(completion: @escaping ([String: Any]?) -> Void) {
    guard movieOutput.isRecording else {
      completion(nil)
      return
    }
    onVideoStopCallback = completion
    sessionQueue.async { [weak self] in
      self?.movieOutput.stopRecording()
    }
  }

  func fileOutput(
    _ output: AVCaptureFileOutput,
    didFinishRecordingTo outputFileURL: URL,
    from connections: [AVCaptureConnection],
    error: Error?
  ) {
    let cb = onVideoStopCallback
    onVideoStopCallback = nil
    let thumbURL = pendingVideoThumbURL
    let filterId = pendingVideoFilterId
    let mirror = pendingVideoMirror
    let fallbackDur = Int((Date().timeIntervalSince(videoStartTime ?? Date())) * 1000.0)

    guard error == nil, FileManager.default.fileExists(atPath: outputFileURL.path), let thumbURL = thumbURL else {
      cb?(nil)
      return
    }

    let finalize: (URL) -> Void = { [weak self] finalURL in
      DispatchQueue.global(qos: .userInitiated).async {
        let asset = AVURLAsset(url: finalURL)
        let durMs = Int(CMTimeGetSeconds(asset.duration) * 1000.0)
        var width = 1080
        var height = 1920
        if let track = asset.tracks(withMediaType: .video).first {
          let sz = track.naturalSize.applying(track.preferredTransform)
          width = Int(abs(sz.width))
          height = Int(abs(sz.height))
        }

        // Generate thumbnail from frame 0
        let gen = AVAssetImageGenerator(asset: asset)
        gen.appliesPreferredTrackTransform = true
        if let cg = try? gen.copyCGImage(at: .zero, actualTime: nil) {
          var img = UIImage(cgImage: cg)
          if filterId != "original", finalURL == outputFileURL, let ciIn = CIImage(image: img) {
            let fci = DuvansiFilters.apply(to: ciIn, filterId: filterId)
            if let fcg = self?.ciContext.createCGImage(fci, from: fci.extent) {
              img = UIImage(cgImage: fcg)
            }
          }
          let targetW: CGFloat = 480
          let sc = targetW / max(1, img.size.width)
          let thumbSz = CGSize(width: targetW, height: max(1, img.size.height * sc))
          let renderer = UIGraphicsImageRenderer(size: thumbSz)
          let tImg = renderer.image { _ in img.draw(in: CGRect(origin: .zero, size: thumbSz)) }
          if let data = tImg.jpegData(compressionQuality: 0.84) {
            try? data.write(to: thumbURL, options: .atomic)
          }
        }

        let sizeBytes = ((try? FileManager.default.attributesOfItem(atPath: finalURL.path)[.size]) as? NSNumber)?.intValue ?? 0
        var shaStr = ""
        if let data = try? Data(contentsOf: finalURL, options: .mappedIfSafe) {
          shaStr = String(SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined().prefix(16))
        }

        if mirror {
          AppDelegate.mirrorVideoToAlbum2027(videoURL: finalURL)
        }

        cb?([
          "path": finalURL.path,
          "thumbPath": thumbURL.path,
          "width": max(1, width),
          "height": max(1, height),
          "durationMs": durMs > 0 ? durMs : fallbackDur,
          "sizeBytes": sizeBytes,
          "sha256": shaStr,
        ])
      }
    }

    if filterId != "original" {
      let filteredURL = outputFileURL.deletingPathExtension().appendingPathExtension("f.mov")
      exportFilteredVideo(inputURL: outputFileURL, outputURL: filteredURL, filterId: filterId, completion: finalize)
    } else {
      finalize(outputFileURL)
    }
  }

  private func exportFilteredVideo(
    inputURL: URL,
    outputURL: URL,
    filterId: String,
    replaceInput: Bool = true,
    completion: @escaping (URL) -> Void
  ) {
    try? FileManager.default.removeItem(at: outputURL)
    let asset = AVURLAsset(url: inputURL)
    let composition = AVVideoComposition(asset: asset) { req in
      let out = DuvansiFilters.apply(to: req.sourceImage, filterId: filterId)
      req.finish(with: out, context: nil)
    }
    guard let exporter = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetHighestQuality) else {
      completion(inputURL)
      return
    }
    exporter.outputURL = outputURL
    exporter.outputFileType = .mov
    exporter.videoComposition = composition
    exporter.exportAsynchronously {
      if exporter.status == .completed && FileManager.default.fileExists(atPath: outputURL.path) {
        if replaceInput {
          try? FileManager.default.removeItem(at: inputURL)
          try? FileManager.default.moveItem(at: outputURL, to: inputURL)
          completion(inputURL)
        } else {
          completion(outputURL)
        }
      } else {
        try? FileManager.default.removeItem(at: outputURL)
        completion(inputURL)
      }
    }
  }

  private func normalizeOrientation(_ image: UIImage) -> UIImage {
    if image.imageOrientation == .up { return image }
    UIGraphicsBeginImageContextWithOptions(image.size, false, image.scale)
    image.draw(in: CGRect(origin: .zero, size: image.size))
    let normalized = UIGraphicsGetImageFromCurrentImageContext()
    UIGraphicsEndImageContext()
    return normalized ?? image
  }
}

// MARK: - Native AVPlayer Inline Video / Live Photo PlatformView

final class DuvansiVideoPlayerFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger
  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
  }

  func create(
    withFrame frame: CGRect,
    viewIdentifier viewId: Int64,
    arguments args: Any?
  ) -> FlutterPlatformView {
    let params = args as? [String: Any] ?? [:]
    return DuvansiVideoPlayerView(frame: frame, messenger: messenger, viewId: viewId, params: params)
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    return FlutterStandardMessageCodec.sharedInstance()
  }
}

final class VideoLayerContainer: UIView {
  var playerLayer: AVPlayerLayer?
  override func layoutSubviews() {
    super.layoutSubviews()
    playerLayer?.frame = bounds
  }
}

final class DuvansiVideoPlayerView: NSObject, FlutterPlatformView {
  private let container: VideoLayerContainer
  private let channel: FlutterMethodChannel
  private var player: AVPlayer?
  private let loop: Bool
  private var endObserver: NSObjectProtocol?

  init(frame: CGRect, messenger: FlutterBinaryMessenger, viewId: Int64, params: [String: Any]) {
    self.container = VideoLayerContainer(frame: frame)
    self.channel = FlutterMethodChannel(name: "com.duvansi.app/video_view_\(viewId)", binaryMessenger: messenger)
    self.loop = params["loop"] as? Bool ?? false
    super.init()

    container.backgroundColor = .black
    let path = params["path"] as? String ?? ""
    let autoplay = params["autoplay"] as? Bool ?? false
    let muted = params["muted"] as? Bool ?? false

    if !path.isEmpty && FileManager.default.fileExists(atPath: path) {
      if !muted {
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
      }
      let item = AVPlayerItem(url: URL(fileURLWithPath: path))
      let p = AVPlayer(playerItem: item)
      p.isMuted = muted
      p.automaticallyWaitsToMinimizeStalling = false
      let layer = AVPlayerLayer(player: p)
      layer.videoGravity = .resizeAspectFill
      layer.frame = container.bounds
      container.layer.addSublayer(layer)
      container.playerLayer = layer
      self.player = p

      endObserver = NotificationCenter.default.addObserver(
        forName: .AVPlayerItemDidPlayToEndTime,
        object: item,
        queue: .main
      ) { [weak self] _ in
        guard let self = self else { return }
        if self.loop {
          self.player?.seek(to: .zero)
          self.player?.play()
        } else {
          self.channel.invokeMethod("onCompleted", arguments: nil)
        }
      }

      if autoplay {
        p.play()
      }
    }

    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(nil)
        return
      }
      switch call.method {
      case "play":
        self.player?.play()
        result(true)
      case "pause":
        self.player?.pause()
        result(true)
      case "seekTo":
        let args = call.arguments as? [String: Any]
        let ms = args?["ms"] as? Double ?? 0
        self.player?.seek(to: CMTime(seconds: ms / 1000.0, preferredTimescale: 600))
        result(true)
      case "setMuted":
        let args = call.arguments as? [String: Any]
        self.player?.isMuted = args?["muted"] as? Bool ?? false
        result(true)
      case "getPosition":
        let posSec = CMTimeGetSeconds(self.player?.currentTime() ?? .zero)
        let durSec = CMTimeGetSeconds(self.player?.currentItem?.duration ?? .zero)
        result([
          "positionMs": posSec.isFinite ? Int(posSec * 1000) : 0,
          "durationMs": durSec.isFinite ? Int(durSec * 1000) : 0,
        ])
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  func view() -> UIView {
    return container
  }

  deinit {
    if let obs = endObserver {
      NotificationCenter.default.removeObserver(obs)
    }
    player?.pause()
    player = nil
    channel.setMethodCallHandler(nil)
  }
}

// MARK: - CoreLocation Helper

final class LocationHelper: NSObject, CLLocationManagerDelegate {
  private let manager = CLLocationManager()
  private var authCallback: (() -> Void)?
  private var locCallback: (([String: Any]?) -> Void)?

  override init() {
    super.init()
    manager.delegate = self
    manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
  }

  func currentStatus() -> CLAuthorizationStatus {
    return manager.authorizationStatus
  }

  func requestAuthorization(completion: @escaping () -> Void) {
    let status = manager.authorizationStatus
    if status != .notDetermined {
      completion()
      return
    }
    authCallback = completion
    manager.requestWhenInUseAuthorization()
  }

  func fetchCurrentLocation(completion: @escaping ([String: Any]?) -> Void) {
    let status = manager.authorizationStatus
    guard status == .authorizedWhenInUse || status == .authorizedAlways else {
      completion(nil)
      return
    }
    if let cached = manager.location, abs(cached.timestamp.timeIntervalSinceNow) < 180 {
      geocode(cached, completion: completion)
      return
    }
    locCallback = completion
    manager.requestLocation()
  }

  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    if manager.authorizationStatus != .notDetermined {
      let cb = authCallback
      authCallback = nil
      cb?()
    }
  }

  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    guard let loc = locations.last else {
      let cb = locCallback
      locCallback = nil
      cb?(nil)
      return
    }
    let cb = locCallback
    locCallback = nil
    if let cb = cb {
      geocode(loc, completion: cb)
    }
  }

  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    let cb = locCallback
    locCallback = nil
    cb?(nil)
  }

  private func geocode(_ loc: CLLocation, completion: @escaping ([String: Any]?) -> Void) {
    let geocoder = CLGeocoder()
    geocoder.reverseGeocodeLocation(loc, preferredLocale: Locale(identifier: "vi_VN")) { placemarks, _ in
      let place = placemarks?.first
      let parts = [place?.subLocality ?? place?.thoroughfare, place?.subAdministrativeArea ?? place?.locality]
        .compactMap { $0 }
        .filter { !$0.isEmpty }
      let label = parts.isEmpty
        ? String(format: "%.4f, %.4f", loc.coordinate.latitude, loc.coordinate.longitude)
        : parts.joined(separator: ", ")
      completion([
        "lat": loc.coordinate.latitude,
        "lng": loc.coordinate.longitude,
        "label": label,
      ])
    }
  }
}

// MARK: - PHPicker Custom Avatar Helper

final class AvatarPickerHelper: NSObject, PHPickerViewControllerDelegate {
  private var saveDir: URL?
  private var completion: ((String?) -> Void)?

  func pickSquareAvatar(
    from viewController: UIViewController,
    saveTo dir: URL,
    completion: @escaping (String?) -> Void
  ) {
    self.saveDir = dir
    self.completion = completion
    var config = PHPickerConfiguration(photoLibrary: .shared())
    config.filter = .images
    config.selectionLimit = 1
    let picker = PHPickerViewController(configuration: config)
    picker.delegate = self
    viewController.present(picker, animated: true)
  }

  func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
    picker.dismiss(animated: true)
    guard let item = results.first?.itemProvider,
          item.canLoadObject(ofClass: UIImage.self),
          let dir = saveDir else {
      finish(nil)
      return
    }
    item.loadObject(ofClass: UIImage.self) { [weak self] obj, _ in
      guard let img = obj as? UIImage else {
        DispatchQueue.main.async { self?.finish(nil) }
        return
      }
      let saved = Self.saveSquare(img, to: dir)
      DispatchQueue.main.async { self?.finish(saved) }
    }
  }

  private func finish(_ path: String?) {
    let cb = completion
    completion = nil
    cb?(path)
  }

  private static func saveSquare(_ image: UIImage, to dir: URL) -> String? {
    let side = min(image.size.width, image.size.height)
    let originX = (image.size.width - side) / 2
    let originY = (image.size.height - side) / 2
    let target = CGSize(width: 512, height: 512)
    let renderer = UIGraphicsImageRenderer(size: target)
    let squared = renderer.image { _ in
      let scale = 512.0 / max(1, side)
      let drawRect = CGRect(
        x: -originX * scale,
        y: -originY * scale,
        width: image.size.width * scale,
        height: image.size.height * scale
      )
      image.draw(in: drawRect)
    }
    guard let data = squared.jpegData(compressionQuality: 0.90) else { return nil }
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    if let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
      for f in files where f.lastPathComponent.hasPrefix("avatar_") && f.pathExtension == "jpg" {
        try? FileManager.default.removeItem(at: f)
      }
    }
    let dst = dir.appendingPathComponent("avatar_\(Int(Date().timeIntervalSince1970 * 1000)).jpg")
    do {
      try data.write(to: dst, options: .atomic)
      return dst.path
    } catch {
      return nil
    }
  }
}
