# Release

How a version reaches people who do not build it themselves. Steps 1 to 3 are done once, by the owner: they need a person, a payment and
a password. Step 4 is one command. `scripts/release.sh --check` says at any time what is still missing.

## 1. Join the Apple Developer Program

<https://developer.apple.com/programs/enroll/>, as an individual. USD 99 a year. Apple checks who you are, which can take days.

Everybody who downloads the app can read the legal name of the member in its signature. An organization shows its own name instead, and needs
a D-U-N-S number.

## 2. Make the certificate

1. Keychain Access, menu Keychain Access, Certificate Assistant, "Request a Certificate From a Certificate Authority…". Enter your mail address, choose
   "Saved to disk". The private key stays in the keychain.
2. <https://developer.apple.com/account/resources/certificates/add>: "Developer ID Application". Upload the file of step 1, download the
   certificate, and open it with a double click.
3. `security find-identity -v -p codesigning` now lists "Developer ID Application: …". If it does not, the Mac lacks Apple's certificate in between:
   install "Developer ID - G2" from <https://www.apple.com/certificateauthority/> and look again.
4. Export certificate and key from Keychain Access as a `.p12` file with a password, and keep it where you keep passwords. Never here: this
   repository is public.

## 3. Let `notarytool` and `gh` sign in

1. <https://account.apple.com>, Sign-In and Security, App-Specific Passwords: make one for "notarytool".
2. ```bash
   xcrun notarytool store-credentials sticky-note
   ```
   It asks for the mail address of the account, the password of step 1 and the Team ID, which is on the membership page. For the question
   about an App Store Connect key, press Return. The keychain keeps the answers, and no file of this repository knows them.
3. `gh auth login`, for github.com. The script makes the draft with it.

## 4. Release

1. On `main`, `VERSION` holds the new number, `docs/releases/<version>.md` its text, and CI is green.
2. `scripts/release.sh`. It builds, signs, waits for Apple and makes a **draft** on GitHub. Leave this folder alone
   meanwhile: when it changes, the script stops, because the tag has to name what was built.
3. Download the draft on another Mac, best one that never had the app. Open it: macOS asks once whether to open an app from the internet, and
   nothing else. Set a reminder, quit the app, and wait for the notification.
4. Press Publish.

After the first release, change `README.md` § Install and "Cài đặt" in the guides: the first way is then the download, from
<https://github.com/trongvanphan/sticky-note-macos/releases/latest>. The app never looks for updates itself (N-20), so say there how to hear
of new versions: on GitHub, Watch, Custom, Releases.

## What the signature changes

Notarization needs the hardened runtime. `Resources/StickyNote.entitlements` lists what the app may still do in it: the microphone. A copy from
`scripts/install.sh` stays signed ad hoc and does not use it. Whoever replaces such a copy with a release is asked once more about
notifications and the microphone.
