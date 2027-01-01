# Air Remote

An iPhone remote for LG webOS TVs. It talks to the TV directly over your Wi-Fi, without an account or a cloud service.

- **Air Mouse** moves the TV's pointer with a touchpad, or by pointing the iPhone like LG's Magic Remote. Choose Swipe
  to move through menus as with the arrow keys. A tap with two fingers goes back, one with three goes home.
- **Remote** has the D-pad, numbers, volume, channels and media keys. Volume, channel and arrow keys repeat while held.
- **Keyboard** types into the text field that is open on the TV.
- **Apps** opens any installed app or switches the input.
- **Voice** understands "volume up", "open Netflix", "HDMI 1" or "turn off". Anything else is typed or searched for.
  iOS turns your speech into text and may use Apple's servers for that.
- **Shortcuts** at the top hold up to five apps, inputs or keys. One switches the sound between Bluetooth headphones
  and the TV, another opens the TV's list of Bluetooth devices. Tap the pencil to change them.

Needs an iPhone with iOS 17 or later and an LG TV with webOS (2014 or later).

## Install it on your iPhone

GitHub builds the app on every push. Apple only lets an iPhone run apps that are signed with someone's Apple
Account, so the last step happens with yours. Pick one way:

| | You need | Keeps working |
| --- | --- | --- |
| [iloader](#iloader) | A free Apple Account and a computer | 7 days, then you install it again from the computer |
| [SideStore or AltStore](#sidestore-or-altstore) | A free Apple Account, and a computer once to set it up | As long as it is refreshed every 7 days, which these apps do for you |
| [TestFlight](#testflight) | The paid Apple Developer Program | 90 days per build. New builds arrive by themselves |
| [Xcode](#xcode) | A Mac | 7 days, or a year with the paid program |

With a free account, iOS asks you to trust your own Apple Account under Settings, General, VPN & Device Management, and
to turn on Developer Mode under Settings, Privacy & Security.

### iloader

1. Download `AirRemote.ipa` from the
   [latest release](https://github.com/ngtianxun08/ios-lg-tv-controller/releases/latest). There is none until the
   `main` branch has been built. Until then, sign in to GitHub and get it from the latest run under
   [Actions](https://github.com/ngtianxun08/ios-lg-tv-controller/actions/workflows/build.yml).
2. Install [iloader](https://iloader.app) on a Windows, Mac or Linux computer and connect the iPhone with a cable.
3. Sign in with your Apple Account, choose the iPhone and install the file.

[Sideloadly](https://sideloadly.io) works the same way.

### SideStore or AltStore

1. Install [SideStore](https://docs.sidestore.io/docs/installation/prerequisites) by following its guide. You connect
   the iPhone to a computer once. After that it installs and refreshes apps by itself.
   [AltStore](https://faq.altstore.io) works too, but needs the computer for every refresh.
2. On the iPhone, add this source under Sources. It exists once there is a release.

   ```
   https://github.com/ngtianxun08/ios-lg-tv-controller/releases/latest/download/altstore-source.json
   ```

3. Install Air Remote from it. Updates show up in the same place.

Signing in to an Apple Account inside SideStore
[fails for many people](https://github.com/SideStore/SideStore/issues/1709) at times. Don't keep trying, Apple may lock
the account. Use iloader until it works again.

### TestFlight

Once this is set up, every push to `main` ends up on your iPhone without a computer.

1. In [App Store Connect](https://appstoreconnect.apple.com), register the bundle ID
   `io.github.ngtianxun08.airremote` and create an app with it.
2. Under Users and Access, Integrations, create a team API key with the Admin role and download it.
3. In this repository, open Settings, Secrets and variables, Actions, and add

   | Kind | Name | Value |
   | --- | --- | --- |
   | Variable | `APPLE_TEAM_ID` | Your team ID, from the membership page of your developer account |
   | Variable | `ASC_KEY_ID` | The ID of the key |
   | Variable | `ASC_ISSUER_ID` | The issuer ID shown above the list of keys |
   | Secret | `ASC_PRIVATE_KEY` | The contents of the downloaded `.p8` file |

4. Run the Build workflow on `main`. When the build shows up in App Store Connect, add yourself as an internal
   tester and open TestFlight on the iPhone.

### Xcode

Open `AirRemote.xcodeproj`, choose your team under Signing & Capabilities, connect the iPhone and press Run. If the
bundle ID is taken, change it to one of your own. GitHub builds the app with Xcode 27.

## Connect to the TV

1. Connect the iPhone and the TV to the same network. Guest networks often keep devices apart.
2. On the TV, turn on LG Connect Apps, or Mobile TV On, in the network settings. Many models have it on already.
3. Open Air Remote, tap Find TV and allow access to the local network.
4. Choose your TV and accept the request that appears on its screen. If the TV's own remote is lost, choose to use a
   code instead, or accept with another remote app within half a minute.

The app connects by itself from then on, also after the router gives the TV a new address.

### Turning the TV on

Turning the TV off always works. Turning it on needs the TV to stay reachable in standby:

- Turn on "Turn on via Wi-Fi". Depending on the model it is under General, Devices, TV Management, or under Support,
  IP Control Settings, Wake on LAN.
- Turn on Quick Start+ or Always Ready as well if the TV still doesn't wake up.

iPhone apps may not send network broadcasts without a special permission from Apple. Air Remote therefore sends the
wake-up packet to the TV's last address, which some TVs and routers ignore in deep standby.

## Privacy

The app collects nothing. The TVs you pair and their keys are saved on your iPhone and in its backups, nowhere else.

## Development

| Folder | Contents |
| --- | --- |
| `AirRemote/Core` | LG's SSAP protocol, pointer math and voice commands. Only uses Foundation |
| `AirRemote/TV` | Pairing and the connection to the TV |
| `AirRemote/Network` | WebSocket, finding TVs, Wake-on-LAN |
| `AirRemote/UI` | The screens |
| `TestSupport` | A mock TV that behaves like webOS and records what it is asked to do |

There are no dependencies. The tests don't need a TV:

```
xcodebuild test -project AirRemote.xcodeproj -scheme AirRemote -destination 'platform=iOS Simulator,name=iPhone 17'
```

[`build.yml`](.github/workflows/build.yml) runs them on a large and a small iPhone, packages the app, and publishes a
release for every push to `main`.

The protocol isn't documented by LG. This app follows what
[lgtv2](https://github.com/hobbyquaker/lgtv2) and [aiowebostv](https://github.com/home-assistant-libs/aiowebostv) have
worked out.

## License

[MIT](LICENSE). You may use, change and pass on this app, as long as you keep the copyright notice.

The signed pairing request in `Registration.swift` isn't covered by that. It is LG's own test certificate, which
open-source webOS clients such as lgtv2 share.

Air Remote is not made by or affiliated with LG Electronics. LG and webOS are trademarks of LG Electronics.
