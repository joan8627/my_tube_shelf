import Cocoa
import FlutterMacOS
import StoreKit

@main
class AppDelegate: FlutterAppDelegate {
    override func applicationDidFinishLaunching(_ notification: Notification) {
        guard let mainFlutterWindow = self.mainFlutterWindow,
            let flutterViewController = mainFlutterWindow.contentViewController
                as? FlutterViewController
        else {
            print("Error: Could not get FlutterViewController")
            return
        }

        let binaryMessenger = flutterViewController.engine.binaryMessenger
        let icloudChannel = FlutterMethodChannel(
            name: "technology.futureflow.nagreminder/icloud",
            binaryMessenger: binaryMessenger
        )

        icloudChannel.setMethodCallHandler({
            (call: FlutterMethodCall, result: @escaping FlutterResult) -> Void in
            let store = NSUbiquitousKeyValueStore.default

            switch call.method {
            case "saveToICloud":
                guard let args = call.arguments as? [String: Any],
                    let key = args["key"] as? String,
                    let value = args["value"] as? String
                else {
                    result(
                        FlutterError(
                            code: "INVALID_ARGS", message: "Key and value required", details: nil))
                    return
                }
                store.set(value, forKey: key)
                store.synchronize()
                result(nil)

            case "readFromICloud":
                guard let args = call.arguments as? [String: Any],
                    let key = args["key"] as? String
                else {
                    result(
                        FlutterError(code: "INVALID_ARGS", message: "Key required", details: nil))
                    return
                }
                store.synchronize()
                result(store.string(forKey: key))

            case "getAllICloudRecords":
                store.synchronize()
                result(store.dictionaryRepresentation)

            case "deleteFromICloud":
                guard let args = call.arguments as? [String: Any],
                    let key = args["key"] as? String
                else {
                    result(
                        FlutterError(code: "INVALID_ARGS", message: "Key required", details: nil))
                    return
                }
                store.removeObject(forKey: key)
                store.synchronize()
                result(nil)

            case "deleteAllICloudRecords":
                let dict = store.dictionaryRepresentation
                for key in dict.keys {
                    store.removeObject(forKey: key)
                }
                store.synchronize()
                result(nil)

            default:
                result(FlutterMethodNotImplemented)
            }
        })

        NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: NSUbiquitousKeyValueStore.default,
            queue: .main
        ) { _ in
            icloudChannel.invokeMethod("onICloudDataChanged", arguments: nil)
        }

        let storefrontChannel = FlutterMethodChannel(
            name: "com.yourcompany.app_update/storefront",
            binaryMessenger: binaryMessenger
        )

        storefrontChannel.setMethodCallHandler {
            (call: FlutterMethodCall, result: @escaping FlutterResult) in
            if call.method == "getStorefrontCountryCode" {
                if #available(macOS 10.15, *) {
                    if let storefront = SKPaymentQueue.default().storefront {
                        result(storefront.countryCode)
                    } else {
                        result(nil)
                    }
                } else {
                    result(nil)
                }
            } else {
                result(FlutterMethodNotImplemented)
            }
        }

        RegisterGeneratedPlugins(registry: flutterViewController)
        super.applicationDidFinishLaunching(notification)
    }
    override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return true
    }

    override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        return true
    }
}
