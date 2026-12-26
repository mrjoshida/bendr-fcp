import Cocoa

@main
class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ aNotification: Notification) {
        // Wrapper app exists solely to host and register BENDRService.pluginkit with macOS PlugInKit.
    }
}
