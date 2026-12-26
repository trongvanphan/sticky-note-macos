# Research of 2026-12-25: what to add after version 1

Public pages and App Store reviews. A lead, not a decision: decisions are in `../02-requirements/features.md` and the
ADRs. "I" marks an inference of the researcher.

> What came of it: built are 1 to 5, 7 and 10, links to web pages of 6, and Services of 9. Not built are links between notes,
> 8, and Shortcuts. Tables, named under § 3 as something to leave out, were built in 1.3 because the owner asked (ADR 0009).
> The text below is left as it was written.

**Limits of the evidence**
- Reddit is blocked to my tools, so no Reddit evidence is included.
- Apple Discussions, MacRumors and Tinhte pages refused direct reading. Anything cited from them comes from search extracts, marked †.
- Hacker News has almost nothing on Mac sticky notes, so demand evidence comes mostly from US App Store reviews.
- I found no Vietnamese thread asking for a sticky-note app. Vietnamese demand is inferred from input-method bug reports, lunar-calendar apps and Zalo guides.
- "I" marks my own inference.

## 1. Feature table

| Feature | Who has it | Evidence of demand | Effort | Fits? |
|---|---|---|---|---|
| Typing that survives OpenKey, EVKey and Telex | Nobody advertises it | VS Code Markdown loses Vietnamese accents: [OpenKey #152](https://github.com/tuyenvm/OpenKey/issues/152), [#214](https://github.com/tuyenvm/OpenKey/issues/214) (EVKey too) | M | Yes, essential |
| Reminders in natural language | Notel (examples all English), Noticky (reminders), Zhorn (alarms, recurring) | [Notel](https://getnotel.app/support/smart-calc-and-smart-reminders/) sells it; few reviews ask for it | L | Yes, all local |
| Hide a note until a time | Zhorn; Notel returns the note when due | [Zhorn](https://www.zhornsoftware.co.uk/stickies/) | S after reminders | Yes, reduces clutter |
| Automatic snapshots, crash safety | Notel, Tot, SideNotes, FiveNotes | Tot: "lose all my notes"; another app: a power cut "deleted all Sticky Notes"; Stickies lost after upgrades† | M | Yes, trust |
| Remember positions per display setup | Antnotes, Notel | Antnotes: stays put after reconnecting, "literally a dream"; Stickies jump to the primary screen† | M | Yes |
| Paste without formatting | Antinote | Antnotes: "need paste as plain text keyboard shortcut", plus two similar reviews | S | Yes |
| Clickable links and links between notes | Notel, Stickier, SideNotes | "Cannot Add Links… I wish I realized this before paying" | S–M | Yes, without previews |
| Lunar dates | Many Vietnamese calendar apps | [Nhắc Lịch Âm](https://apps.apple.com/vn/app/id6745526506) is a paid app for giỗ, rằm, mùng một | S–M | Yes, offline |
| Show a note only with a chosen app | Antnotes, Noticky, Zhorn | An Antnotes user wants it per web page | M | Yes per app; no per page |
| New note from selected text; Shortcuts | Antnotes, SideNotes, Notel, Tot | [HN](https://news.ycombinator.com/item?id=20821018): "Please… support applescript or some cli" | M | Yes |
| Print or save as PDF | Notel, Noticky, KNotes | SideNotes: "My only complaint…"; one other review | S | Yes |
| Small-note toolbar that hides | – | "The toolbar… obstructs me when I'm typing" | S | Yes, check in v1 |
| Calculations in a note | Notel, Antinote, Heynote | Vendor feature only | M | Borderline |
| Lock with Touch ID | Notel, Noticky | Vendor feature only | M | No, files are plain Markdown |
| Sync | Tot, SideNotes, Stickier, Noticky | The most frequent request, and also a frequent source of data-loss reviews | L | No for now |
| Hide from screen sharing | Noticky | [Not reliable since 15.4](https://developer.apple.com/forums/thread/792152) | S | No, false promise |
| AI, MCP, clipboard history, timers | Noticky, Unclutter, Antinote | Noticky says MCP was a common request | L | No |

**Other apps checked**
- **Raycast Notes** shows one note at a time.
- **Apple Quick Note** cannot be locked and lives in Notes.
- **KNotes** is [unmaintained](https://apps.kde.org/knotes/).
- **Microsoft's new Sticky Notes** was [criticised](https://www.gizchina.com/2024/08/09/microsofts-sticky-notes-update-why-users-are-not-happy/) for lost features, slowness and forced OneNote integration. That is a warning about bloat.
- **Post-it** centres on photographing paper notes.
- **Simple Sticky Notes** has alarms and locking.
- **FiveNotes 3** has five-note style quick access, tasks and Markdown.

## 2. Ranked top 10

### 1. Vietnamese typing safety
OpenKey works by sending Backspace and retyping the letter. In the VS Code case, the cause was an extension that took over the Backspace key.

*Accept when:*
- Typing `tieengs vieetj` in Telex and `tie61ng vie65t` in VNI gives "tiếng việt" in a plain line, a checklist item, a bullet, a heading and the title. Test with Apple's Telex, OpenKey and EVKey, at 40 ms per key.
- No automatic formatting, saving or restyling happens while text is still being composed, or in the middle of a word.
- "Ẫ", "Ộ" and "ỷ" are never clipped on any paper, at any size, including the collapsed title.

*Pitfalls:*
- Backspace at the start of a list item must still behave normally for synthetic keys.
- In OpenKey's full Telex, `[` and `]` are typing keys (ơ, ư). Typing `[ ]` or `[[` cannot be the only way to make a checklist or link.
- Turn off autocorrect, smart quotes and dash replacement by default.
- Normalise to composed Unicode for search and file names, but not while typing.

### 2. Reminders in Vietnamese and English
*Accept when:*
- All phrases below give the listed result with the clock fixed at 2026-12-25 22:00, Asia/Ho_Chi_Minh, in an automated test.
- Nothing is scheduled until the user confirms a chip that shows the full date, for example "Th 7, 26/12/2026 21:00".
- A reminder that came due while the Mac slept or the app was closed appears once on wake or launch, marked late.

*Pitfalls:*
- Do not use Apple's `NSDataDetector` for Vietnamese (results below).
- Ad hoc signing gives the app no stable identity, so permissions may be lost after an update ([Apple engineer](https://developer.apple.com/forums/thread/795739)). Reports about notifications in ad hoc apps conflict, so test on a clean Mac and keep an in-app alert as fallback.
- Focus modes hide banners. The note itself should come forward.
- Offer snooze; Notel has none.

### 3. Automatic local snapshots
*Accept when:*
- Force-quitting during typing loses at most 2 seconds of text.
- One click restores any note to yesterday's version, and the current version is kept.
- A damaged file is set aside and reported, never overwritten.

*Pitfalls:* image size; edits made by another app; a clear limit on disk use.

### 4. Display memory
*Accept when:*
- Unplugging and reconnecting a monitor returns every note to within 1 point of its place.
- "Gather notes here" brings every note onto the current screen.
- No note can ever be fully off-screen after a resolution change.

*Pitfalls:* identical monitors, changing display IDs, and saving the temporary positions macOS assigns.

### 5. Paste as plain text
*Accept when:*
- ⇧⌥⌘V pastes with the note's own font and colour.
- A setting makes this the default for ⌘V.
- Default font and default paper are independent settings.

*Pitfalls:* keep links and line breaks; test text from Word, Zalo and web pages.

### 6. Links
*Accept when:*
- Pasted web, mail and file links open with ⌘-click.
- A link to another note still works after that note is renamed.
- No network request is made, checked with a network monitor.

*Pitfalls:* no link previews, since they need the network; detect links only after a space, not mid-word.

### 7. Lunar dates
*Accept when:*
- "rằm" gives 2027-01-22 and "mùng 5 Tết" gives 2027-02-10.
- A yearly giỗ on a lunar date is correct for the next 10 years against a published almanac.
- The chip shows both solar and lunar dates.

*Pitfalls:*
- Apple's [Vietnamese calendar](https://developer.apple.com/documentation/foundation/calendar/identifier-swift.enum/vietnamese) needs macOS 26. Older systems need a small tested algorithm in UTC+7.
- The Chinese calendar can differ from the Vietnamese one in some years.
- Define what happens with leap months and with day 30 in a 29-day month.

### 8. Attach a note to an app
*Accept when:*
- A note attached to Excel appears within 0.3 seconds of Excel becoming active, and hides when it is not.
- No Accessibility permission is requested.
- The library always shows attached notes, with the app name.

*Pitfalls:* users will think hidden notes are lost; per-page linking needs invasive permissions.

### 9. Capture from other apps
*Accept when:*
- Selecting text anywhere and choosing Services → New Sticky Note creates a note with that text.
- Shortcuts offers create, append and find.
- Focus returns to the previous app afterwards.

*Pitfalls:* some apps do not support Services; avoid needing Accessibility permission.

### 10. Print and PDF
*Accept when:*
- ⌘P prints one note with accents, images and checkboxes intact.
- Selected notes can be saved as one PDF.
- Dark papers print as light.

*Pitfalls:* page breaks and ink use.

## 3. What to leave out

- **Sync and accounts.** People ask for it, but it breaks the no-network promise and causes data-loss complaints. If added later, let users choose their notes folder, and only after conflict handling is tested.
- **AI, MCP, chat.** Heavy, and hard to square with "private".
- **Touch ID lock.** Misleading while the files are readable Markdown. It would need real encryption.
- **Hiding from screen sharing.** Developers report that macOS 15.4 and later ignore the setting for modern capture.
- **VietQR and Zalo integration.** VietQR use is huge ([over 10 billion NAPAS QR transactions](https://anninhthudo.vn/hon-10-ty-giao-dich-thanh-toan-bang-ma-qr-qua-napas-chi-trong-9-thang-dau-nam-post673219.antd) in nine months of 2026), but I found nobody asking for it in notes. A wrong payment code would do real harm. Pasting a QR image already works with v1 images.
- **Clipboard history, timers, mind maps, tables, video, stickers, drawing.** These turn a sticky note into Notel.
- **Currency conversion.** Needs the network.
- **Rating pop-ups.** Reviewers punish them: "Stop Reminding Me to Give a Rating".
- **A built-in updater.** Conflicts with no network code. Offer a "Releases page" link instead.

## 4. Distribution without a paid Apple account

**Downloaded from GitHub in a browser**
- Since macOS Sequoia, Control-click → Open [no longer bypasses](https://developer.apple.com/news/?id=saqachfa) Gatekeeper.
- The app must at least be ad hoc signed. On Apple silicon, fully unsigned code [does not run at all](https://eclecticlight.co/2026/08/11/how-can-you-run-code-that-hasnt-been-notarised/).

**Steps for the user** ([Apple guide, macOS 27](https://support.apple.com/guide/mac-help/open-a-mac-app-from-an-unidentified-developer-mh40616/mac), [Apple support](https://support.apple.com/en-us/102445))
1. Unzip the app and drag it to Applications.
2. Open it. macOS says it cannot check the app for malicious software. Click **Done**, not **Move to Trash**.
3. Open System Settings → Privacy & Security and scroll to Security.
4. Click **Open Anyway**. The button is there for about an hour after the failed attempt.
5. Confirm, and enter the login password.

Expect to repeat this for each manually downloaded update (I).

**Unconfirmed:** a test on macOS 26.6.1 found a quarantined ad hoc app was sent to the Trash dialog, but it did not report trying Open Anyway. Some developers also report an "is damaged" message for such apps. Test the exact release file on a clean macOS 26 and a clean macOS 27 before publishing instructions.

**Homebrew**
- The official cask list is closed to this app. Casks that fail Gatekeeper were [set to be disabled in September 2026](https://brew.sh/2025/11/12/homebrew-5.0.0). OpenKey's [cask](https://formulae.brew.sh/cask/openkey) shows "disabled 2026-09-01, fails Gatekeeper check".
- Your own tap still works: `brew install --cask owner/tap/app`. The full name [trusts only that cask](https://docs.brew.sh/Tap-Trust).
- It does **not** avoid the warning. Homebrew [applies quarantine](https://docs.brew.sh/Homebrew-Security-and-Supply-Chain) to cask downloads, so steps 2–5 still apply. The `--no-quarantine` flag was deprecated in 5.0 and no longer appears in the install help here (Homebrew 7.0.21).
- Do not have the tap strip quarantine, or tell people to turn Gatekeeper off. That teaches ordinary users an unsafe habit.

**What USD 99 a year changes** ([enrolment](https://developer.apple.com/support/enrollment/))
- It gives a Developer ID certificate and notarization. Users then see one normal "downloaded from the Internet" question.
- It gives a stable identity, so permissions should survive updates.
- It removes the Gatekeeper bar to the official Homebrew list, which still has [notability rules](https://docs.brew.sh/Acceptable-Casks).
- An individual's legal name is shown as the App Store seller. I expect it is also visible in the Developer ID signature (I).

**Fee waiver** ([Apple](https://developer.apple.com/support/fee-waiver/))
- Only for nonprofits, accredited schools and government bodies that are legal entities. Individuals and single-person businesses are excluded, and being free or open source does not qualify by itself.
- The page lists no countries, so I could not confirm Vietnam.
- A Vietnamese university or registered nonprofit could apply and publish the app under its own name (I).

**Recommendation:** pay the USD 99 before promoting the app to the general public. Until then, call it a preview for technical users. [Tinykey](https://github.com/frzzyone/tinykey), an OpenKey successor, says it took this route: Developer ID, notarized, own tap.

## Sources

**Apps**
- [Notel](https://getnotel.app/): [reminders](https://getnotel.app/support/smart-calc-and-smart-reminders/), [not firing](https://getnotel.app/support/reminders-not-firing/), [settings](https://getnotel.app/support/every-setting-explained/), [slash commands](https://getnotel.app/support/slash-commands-and-objects/)
- App Store: [Antnotes](https://apps.apple.com/app/antnotes/id808734429), [SideNotes](https://apps.apple.com/ca/app/id1441958036), [Noticky](https://apps.apple.com/us/app/noticky/id6770181778), [Stickier](https://apps.apple.com/us/app/stickier/id6447073047?mt=12), [FiveNotes 3](https://apps.apple.com/us/app/fivenotes-3/id6466815474)†, [Post-it](https://apps.apple.com/app/post-it/id1475777828)†
- [Tot](https://tot.rocks/), [Antinote](https://antinote.io/), [Raycast Notes](https://manual.raycast.com/notes), [Heynote](https://heynote.com/), [Unclutter](https://unclutterapp.com/), [Quick Note](https://support.apple.com/guide/notes/create-a-quick-note-apdf028f7034/mac), [Simple Sticky Notes](https://www.ghacks.net/2017/11/28/simple-sticky-notes-for-windows/)†

**Complaints**
- Quoted reviews come from Apple's public US review feed for Antnotes, SideNotes, Tot, Unclutter, [Stickies](https://apps.apple.com/app/id1572061218) and [Sticky Notes](https://apps.apple.com/app/id1218797101).
- [Stickies lost after an upgrade](https://discussions.apple.com/thread/250755312?page=1)†, [Stickies on an external display](https://forums.macrumors.com/threads/external-stickies-display.437998/)†

**Vietnamese**
- [OpenKey](https://github.com/tuyenvm/OpenKey), and its [macOS 27 Spotlight fix](https://github.com/tuyenvm/OpenKey/pull/346)
- [Date and time notation in Vietnam](https://en.wikipedia.org/wiki/Date_and_time_notation_in_Vietnam), [Zalo reminders](https://cellphones.com.vn/sforum/cach-tao-nhac-hen-tren-zalo)†

**Method note:** I wrote no app code and changed no repository. I did run small throwaway lookups on this Mac for the lunar dates, the date detector and the review feed.
