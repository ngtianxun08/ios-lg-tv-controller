import Foundation

/// How the user proves to the TV that this phone may control it.
enum PairingMethod: String, Sendable {
    /// The TV shows a yes/no question, answered with the TV's own remote.
    case prompt = "PROMPT"
    /// The TV shows a code, typed into the app. Works without the TV's remote.
    case pin = "PIN"
}

/// The payload that asks the TV for permission to control it.
enum Registration {
    static func payload(clientKey: String?, method: PairingMethod, signed: Bool) -> JSON {
        var members: [String: JSON] = [
            "forcePairing": false,
            "pairingType": .string(method.rawValue),
            "manifest": signed ? signedManifest : unsignedManifest,
        ]
        if let clientKey { members["client-key"] = .string(clientKey) }
        return .object(members)
    }

    private static let permissions = [
        "LAUNCH", "LAUNCH_WEBAPP", "APP_TO_APP", "CLOSE", "TEST_OPEN", "TEST_PROTECTED",
        "CONTROL_AUDIO", "CONTROL_DISPLAY", "CONTROL_INPUT_JOYSTICK", "CONTROL_INPUT_MEDIA_RECORDING",
        "CONTROL_INPUT_MEDIA_PLAYBACK", "CONTROL_INPUT_TV", "CONTROL_POWER", "CONTROL_TV_SCREEN",
        "READ_APP_STATUS", "READ_CURRENT_CHANNEL", "READ_INPUT_DEVICE_LIST", "READ_NETWORK_STATE",
        "READ_RUNNING_APPS", "READ_TV_CHANNEL_LIST", "WRITE_NOTIFICATION_TOAST", "READ_POWER_STATE",
        "READ_COUNTRY_INFO", "CONTROL_INPUT_TEXT", "CONTROL_MOUSE_AND_KEYBOARD", "READ_INSTALLED_APPS",
        "READ_SETTINGS", "CONTROL_BLUETOOTH",
    ]

    /// Permissions inside the block LG signed. The signature covers this block,
    /// so it has to be sent exactly as it is.
    private static let signedPermissions = [
        "TEST_SECURE", "CONTROL_INPUT_TEXT", "CONTROL_MOUSE_AND_KEYBOARD", "READ_INSTALLED_APPS",
        "READ_LGE_SDX", "READ_NOTIFICATIONS", "SEARCH", "WRITE_SETTINGS", "WRITE_NOTIFICATION_ALERT",
        "CONTROL_POWER", "READ_CURRENT_CHANNEL", "READ_RUNNING_APPS", "READ_UPDATE_INFO",
        "UPDATE_FROM_REMOTE_APP", "READ_LGE_TV_INPUT_EVENTS", "READ_TV_CURRENT_TIME",
    ]

    /// The manifest every open-source webOS client uses. It is a published test
    /// certificate, not a secret. Most TVs need it for the full permission set.
    private static let signedManifest: JSON = [
        "manifestVersion": 1,
        "appVersion": "1.1",
        "permissions": list(permissions),
        "signed": [
            "appId": "com.lge.test",
            "created": "20140509",
            "localizedAppNames": [
                "": "LG Remote App",
                "ko-KR": "리모컨 앱",
                "zxx-XX": "ЛГ Rэмotэ AПП",
            ],
            "localizedVendorNames": ["": "LG Electronics"],
            "permissions": list(signedPermissions),
            "serial": "2f930e2d2cfe083771f68e4fe7bb07",
            "vendorId": "com.lge",
        ],
        "signatures": [["signatureVersion": 1, "signature": .string(signature)]],
    ]

    /// Newer firmware refuses that certificate ("403 blacklisted certificate
    /// detected") but accepts the same request without a signature.
    private static let unsignedManifest: JSON = [
        "manifestVersion": 1,
        "appVersion": "1.1",
        "permissions": list(Set(permissions).union(signedPermissions).sorted()),
    ]

    private static func list(_ names: [String]) -> JSON { .array(names.map(JSON.string)) }

    private static let signature = [
        "eyJhbGdvcml0aG0iOiJSU0EtU0hBMjU2Iiwia2V5SWQiOiJ0ZXN0LXNpZ25pbm",
        "ctY2VydCIsInNpZ25hdHVyZVZlcnNpb24iOjF9.hrVRgjCwXVvE2OOSpDZ58hR",
        "+59aFNwYDyjQgKk3auukd7pcegmE2CzPCa0bJ0ZsRAcKkCTJrWo5iDzNhMBWRy",
        "aMOv5zWSrthlf7G128qvIlpMT0YNY+n/FaOHE73uLrS/g7swl3/qH/BGFG2Hu4",
        "RlL48eb3lLKqTt2xKHdCs6Cd4RMfJPYnzgvI4BNrFUKsjkcu+WD4OO2A27Pq1n",
        "50cMchmcaXadJhGrOqH5YmHdOCj5NSHzJYrsW0HPlpuAx/ECMeIZYDh6RMqaFM",
        "2DXzdKX9NmmyqzJ3o/0lkk/N97gfVRLW5hA29yeAwaCViZNCP8iC9aO0q9fQoj",
        "oa7NQnAtw==",
    ].joined()
}
