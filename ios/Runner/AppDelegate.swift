import AVFoundation
import CoreImage
import CoreLocation
import CryptoKit
import Flutter
import ImageIO
import Photos
import PhotosUI
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, UNUserNotificationCenterDelegate {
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
  func userNotificationCenter(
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

    // Register real AVFoundation camera PlatformView
    registrar.register(DuvansiCameraViewFactory(), withId: "com.duvansi.app/camera_view")

    // 1. Device Capability Detection (silent under-the-hood optimization)
    let deviceChannel = FlutterMethodChannel(name: "com.duvansi.app/device", binaryMessenger: messenger)
    deviceChannel.setMethodCallHandler { call, result in
      if call.method == "getDeviceInfo" {
        result([
          "brand": "Apple",
          "model": Self.hardwareIdentifier(),
          "platform": "ios",
          "osVersion": UIDevice.current.systemVersion,
        ])
      } else {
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
          self.locationHelper.requestAuthorization {
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in
              DispatchQueue.main.async {
                CameraViewHolder.activeView?.configureAndStart()
                self.fetchPermissionStatus { map in result(map) }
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

    // 5. Real AVFoundation Camera controls & capture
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
      case "setConfig":
        let aspect = args?["aspectRatio"] as? String ?? "4:3"
        let high = args?["qualityHigh"] as? Bool ?? true
        camView?.setConfig(aspectRatio: aspect, qualityHigh: high)
        result(true)
      case "switchFacing":
        camView?.switchFacing()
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
        let parts = dayKey.split(separator: "-")
        let year = parts.count > 0 ? String(parts[0]) : "2027"
        let month = parts.count > 1 ? String(parts[1]) : "01"

        let origURL = Self.vaultRoot().appendingPathComponent("originals/\(year)/\(month)/\(dayKey)_\(photoId).jpg")
        let thumbURL = Self.vaultRoot().appendingPathComponent("thumbs/\(year)/\(month)/\(dayKey)_\(photoId)_sm.jpg")

        camView.capturePhoto(
          to: origURL,
          thumbURL: thumbURL,
          filterId: filterId,
          onSuccess: { meta in
            if mirrorToAlbum {
              Self.mirrorToAlbum2027(imageURL: origURL)
            }
            DispatchQueue.main.async { result(meta) }
          },
          onError: { err in
            DispatchQueue.main.async {
              result(FlutterError(code: "CAPTURE_ERR", message: err, details: nil))
            }
          }
        )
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
    let locStatus = locationHelper.currentStatus()
    let locOk = locStatus == .authorizedWhenInUse || locStatus == .authorizedAlways
    UNUserNotificationCenter.current().getNotificationSettings { settings in
      let notifOk = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
      DispatchQueue.main.async {
        completion([
          "camera": camOk,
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
        // Schedule tomorrow at hour:minute once, plus a separate daily repeating trigger starting day after tomorrow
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

  /// Mirrors a captured vault photo into custom Photos album `2027` when user opts in.
  /// Note: Apple iOS always keeps PHAsset items visible in Recents as well.
  static func mirrorToAlbum2027(imageURL: URL) {
    PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
      guard status == .authorized || status == .limited else { return }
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
          if let placeholder = assetReq?.placeholderForCreatedAsset {
            createAlbum.addAssets([placeholder] as NSArray)
          }
        }
      }, completionHandler: nil)
    }
  }
}

// MARK: - Native AVFoundation Camera View (optimized for iPhone 14 Pro Max triple camera)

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

  override func layoutSubviews() {
    super.layoutSubviews()
    previewLayer?.frame = bounds
  }
}

final class DuvansiCameraView: NSObject, FlutterPlatformView, AVCapturePhotoCaptureDelegate {
  private let container: CameraContainerView
  private let session = AVCaptureSession()
  private let photoOutput = AVCapturePhotoOutput()
  private let sessionQueue = DispatchQueue(label: "com.duvansi.camera.session")
  private let ciContext = CIContext()

  private var currentDevice: AVCaptureDevice?
  private var currentInput: AVCaptureDeviceInput?
  private var position: AVCaptureDevice.Position = .back
  private var flashMode: AVCaptureDevice.FlashMode = .auto
  private var qualityHigh = true
  private var pendingZoom: CGFloat = 1.0
  private var isConfigured = false

  private var pendingOrigURL: URL?
  private var pendingThumbURL: URL?
  private var pendingFilterId: String = "original"
  private var onCaptureSuccess: (([String: Any]) -> Void)?
  private var onCaptureError: ((String) -> Void)?

  init(frame: CGRect) {
    self.container = CameraContainerView(frame: frame)
    super.init()
    self.container.backgroundColor = .black

    let previewLayer = AVCaptureVideoPreviewLayer(session: session)
    previewLayer.videoGravity = .resizeAspectFill
    previewLayer.frame = container.bounds
    container.layer.addSublayer(previewLayer)
    container.previewLayer = previewLayer

    configureAndStart()
  }

  func view() -> UIView {
    return container
  }

  func configureAndStart() {
    guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized else { return }
    sessionQueue.async { [weak self] in
      guard let self = self else { return }
      if self.isConfigured {
        if !self.session.isRunning {
          self.session.startRunning()
        }
        return
      }
      self.session.beginConfiguration()
      self.session.sessionPreset = .photo
      if self.session.automaticallyConfiguresCaptureDeviceForWideColor == false {
        self.session.automaticallyConfiguresCaptureDeviceForWideColor = true
      }

      guard let device = self.bestDevice(for: self.position),
            let input = try? AVCaptureDeviceInput(device: device),
            self.session.canAddInput(input) else {
        self.session.commitConfiguration()
        return
      }
      self.session.addInput(input)
      self.currentDevice = device
      self.currentInput = input

      if self.session.canAddOutput(self.photoOutput) {
        self.session.addOutput(self.photoOutput)
        self.photoOutput.maxPhotoQualityPrioritization = .quality
        if #available(iOS 16.0, *) {
          if let dims = device.activeFormat.supportedMaxPhotoDimensions.max(by: {
            Int($0.width) * Int($0.height) < Int($1.width) * Int($1.height)
          }) {
            self.photoOutput.maxPhotoDimensions = dims
          }
        }
      }

      self.session.commitConfiguration()
      self.isConfigured = true
      self.session.startRunning()
      self.applyZoomOnQueue(self.pendingZoom)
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
      self?.applyZoomOnQueue(ratio)
    }
  }

  private func applyZoomOnQueue(_ ratio: CGFloat) {
    guard let device = currentDevice else { return }
    // On builtInTripleCamera / DualWide, videoZoomFactor 1.0 == 0.5x Ultra Wide, 2.0 == 1x Main.
    var targetFactor = ratio
    if let firstSwitch = device.virtualDeviceSwitchOverVideoZoomFactors.first {
      targetFactor = ratio * CGFloat(truncating: firstSwitch)
    }
    let clamped = max(device.minAvailableVideoZoomFactor, min(targetFactor, device.maxAvailableVideoZoomFactor))
    do {
      try device.lockForConfiguration()
      device.videoZoomFactor = clamped
      device.unlockForConfiguration()
    } catch {}
  }

  func setEvBias(_ ev: Float) {
    sessionQueue.async { [weak self] in
      guard let device = self?.currentDevice else { return }
      let clamped = max(device.minExposureTargetBias, min(ev, device.maxExposureTargetBias))
      do {
        try device.lockForConfiguration()
        device.setExposureTargetBias(clamped, completionHandler: nil)
        device.unlockForConfiguration()
      } catch {}
    }
  }

  func setFlash(_ mode: String) {
    switch mode.lowercased() {
    case "on": flashMode = .on
    case "off": flashMode = .off
    default: flashMode = .auto
    }
  }

  func setConfig(aspectRatio: String, qualityHigh: Bool) {
    self.qualityHigh = qualityHigh
    _ = aspectRatio
  }

  func switchFacing() {
    position = (position == .back) ? .front : .back
    sessionQueue.async { [weak self] in
      guard let self = self else { return }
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
      }
      self.session.commitConfiguration()
      self.applyZoomOnQueue(self.position == .front ? 1.0 : self.pendingZoom)
    }
  }

  func focusAt(nx: CGFloat, ny: CGFloat, lock: Bool) {
    guard let previewLayer = container.previewLayer else { return }
    let point = previewLayer.captureDevicePointConverted(
      fromLayerPoint: CGPoint(x: nx * container.bounds.width, y: ny * container.bounds.height)
    )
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

  func capturePhoto(
    to origURL: URL,
    thumbURL: URL,
    filterId: String,
    onSuccess: @escaping ([String: Any]) -> Void,
    onError: @escaping (String) -> Void
  ) {
    guard isConfigured else {
      onError("CAMERA_NOT_READY")
      return
    }
    pendingOrigURL = origURL
    pendingThumbURL = thumbURL
    pendingFilterId = filterId
    onCaptureSuccess = onSuccess
    onCaptureError = onError

    sessionQueue.async { [weak self] in
      guard let self = self else { return }
      let settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
      settings.photoQualityPrioritization = .quality
      if self.photoOutput.supportedFlashModes.contains(self.flashMode) {
        settings.flashMode = self.flashMode
      }
      self.photoOutput.capturePhoto(with: settings, delegate: self)
    }
  }

  func photoOutput(
    _ output: AVCapturePhotoOutput,
    didFinishProcessingPhoto photo: AVCapturePhoto,
    error: Error?
  ) {
    if let error = error {
      onCaptureError?(error.localizedDescription)
      return
    }
    guard let rawData = photo.fileDataRepresentation(),
          let origURL = pendingOrigURL,
          let thumbURL = pendingThumbURL else {
      onCaptureError?("EMPTY_PHOTO_DATA")
      return
    }

    let filterId = pendingFilterId
    let high = qualityHigh
    let successCb = onCaptureSuccess
    let errorCb = onCaptureError

    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
      do {
        try FileManager.default.createDirectory(at: origURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: thumbURL.deletingLastPathComponent(), withIntermediateDirectories: true)

        var outputImage = UIImage(data: rawData)
        if let img = outputImage {
          outputImage = self?.normalizeOrientation(img) ?? img
        }
        if filterId != "original", let img = outputImage, let filtered = self?.applyFilter(img, filterId: filterId) {
          outputImage = filtered
        }

        guard let finalImg = outputImage,
              let jpegData = finalImg.jpegData(compressionQuality: high ? 0.95 : 0.84) else {
          errorCb?("ENCODE_FAILED")
          return
        }
        try jpegData.write(to: origURL, options: .atomic)

        // Generate crisp 480px thumbnail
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

        // SHA-256 checksum
        let digest = SHA256.hash(data: jpegData)
        let shaHex = digest.map { String(format: "%02x", $0) }.joined().prefix(16)

        // Extract basic EXIF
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

        successCb?([
          "path": origURL.path,
          "thumbPath": thumbURL.path,
          "width": Int(finalImg.size.width),
          "height": Int(finalImg.size.height),
          "sizeBytes": jpegData.count,
          "sha256": String(shaHex),
          "iso": iso,
          "shutterSpeed": shutterStr,
        ])
      } catch {
        errorCb?(error.localizedDescription)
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

  private func applyFilter(_ image: UIImage, filterId: String) -> UIImage? {
    guard let ciIn = CIImage(image: image) else { return nil }
    let filter = CIFilter(name: "CIColorMatrix")!
    filter.setValue(ciIn, forKey: kCIInputImageKey)

    switch filterId {
    case "warm":
      filter.setValue(CIVector(x: 1.12, y: 0.04, z: 0, w: 0), forKey: "inputRVector")
      filter.setValue(CIVector(x: 0.02, y: 1.04, z: 0, w: 0), forKey: "inputGVector")
      filter.setValue(CIVector(x: 0, y: 0, z: 0.88, w: 0), forKey: "inputBVector")
      filter.setValue(CIVector(x: 0.045, y: 0.02, z: -0.02, w: 0), forKey: "inputBiasVector")
    case "mono":
      filter.setValue(CIVector(x: 0.33, y: 0.59, z: 0.11, w: 0), forKey: "inputRVector")
      filter.setValue(CIVector(x: 0.33, y: 0.59, z: 0.11, w: 0), forKey: "inputGVector")
      filter.setValue(CIVector(x: 0.33, y: 0.59, z: 0.11, w: 0), forKey: "inputBVector")
      filter.setValue(CIVector(x: 0.02, y: 0.02, z: 0.02, w: 0), forKey: "inputBiasVector")
    case "cool":
      filter.setValue(CIVector(x: 0.90, y: 0, z: 0.04, w: 0), forKey: "inputRVector")
      filter.setValue(CIVector(x: 0, y: 1.02, z: 0.06, w: 0), forKey: "inputGVector")
      filter.setValue(CIVector(x: 0, y: 0.06, z: 1.14, w: 0), forKey: "inputBVector")
      filter.setValue(CIVector(x: -0.015, y: 0.015, z: 0.045, w: 0), forKey: "inputBiasVector")
    case "vintage":
      filter.setValue(CIVector(x: 0.95, y: 0.12, z: 0.05, w: 0), forKey: "inputRVector")
      filter.setValue(CIVector(x: 0.06, y: 0.90, z: 0.04, w: 0), forKey: "inputGVector")
      filter.setValue(CIVector(x: 0.02, y: 0.08, z: 0.78, w: 0), forKey: "inputBVector")
      filter.setValue(CIVector(x: 0.065, y: 0.05, z: 0.035, w: 0), forKey: "inputBiasVector")
    case "rosy":
      filter.setValue(CIVector(x: 1.12, y: 0.04, z: 0.06, w: 0), forKey: "inputRVector")
      filter.setValue(CIVector(x: 0, y: 0.96, z: 0.04, w: 0), forKey: "inputGVector")
      filter.setValue(CIVector(x: 0.04, y: 0, z: 1.08, w: 0), forKey: "inputBVector")
      filter.setValue(CIVector(x: 0.035, y: 0.015, z: 0.035, w: 0), forKey: "inputBiasVector")
    default:
      return image
    }

    guard let outCI = filter.outputImage,
          let cg = ciContext.createCGImage(outCI, from: outCI.extent) else {
      return nil
    }
    return UIImage(cgImage: cg)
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
