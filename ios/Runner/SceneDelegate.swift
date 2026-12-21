import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  override func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    // Until the first frame the window shows the launch screen: in the
    // app's own theme, not the phone's.
    window?.overrideUserInterfaceStyle = AppDelegate.savedInterfaceStyle
    for context in connectionOptions.urlContexts { (UIApplication.shared.delegate as? AppDelegate)?.receiveHouse(context.url) }
  }
  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    for context in URLContexts { (UIApplication.shared.delegate as? AppDelegate)?.receiveHouse(context.url) }
  }
}
