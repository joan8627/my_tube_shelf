import Flutter
import StoreKit
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
    override func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        let controller: FlutterViewController = window?.rootViewController as! FlutterViewController
        let iCloudChannel = FlutterMethodChannel(
            name: "technology.futureflow.nagreminder/icloud",
            binaryMessenger: controller.binaryMessenger)

        iCloudChannel.setMethodCallHandler({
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
            iCloudChannel.invokeMethod("onICloudDataChanged", arguments: nil)
        }

        let storefrontChannel = FlutterMethodChannel(
            name: "com.yourcompany.app_update/storefront",
            binaryMessenger: controller.binaryMessenger
        )

        storefrontChannel.setMethodCallHandler {
            (call: FlutterMethodCall, result: @escaping FlutterResult) in
            if call.method == "getStorefrontCountryCode" {
                if #available(iOS 13.0, *) {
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

        GeneratedPluginRegistrant.register(with: self)
        return super.application(application, didFinishLaunchingWithOptions: launchOptions)
    }
}
