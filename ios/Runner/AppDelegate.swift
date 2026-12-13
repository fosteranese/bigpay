import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  /// Opaque cover shown while the screen is being recorded or mirrored, so
  /// sensitive content can't be captured. (iOS cannot block a plain
  /// screenshot, but it does expose recording/mirroring state.)
  private var captureBlocker: UIView?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(screenCaptureChanged),
      name: UIScreen.capturedDidChangeNotification,
      object: nil
    )
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  @objc private func screenCaptureChanged() {
    DispatchQueue.main.async { [weak self] in
      guard let self else { return }
      guard
        let window = UIApplication.shared.connectedScenes
          .compactMap({ $0 as? UIWindowScene })
          .flatMap({ $0.windows })
          .first(where: { $0.isKeyWindow })
      else { return }

      if UIScreen.main.isCaptured {
        if self.captureBlocker == nil {
          let cover = UIView(frame: window.bounds)
          cover.backgroundColor = .black
          cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
          window.addSubview(cover)
          self.captureBlocker = cover
        }
      } else {
        self.captureBlocker?.removeFromSuperview()
        self.captureBlocker = nil
      }
    }
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}
