<p align="center">
    <img src="https://raw.githubusercontent.com/pmk/week_calendar/main/fastlane/metadata/android/en-US/images/icon.png" alt="Week Calendar" width="300" />
</p>

# Week Calendar

A calendar app showing the week view with CalDAV, Google Calendar, Samsung Calendar, Outlook/Exchange and DAVx⁵ support and displays the current week number in the icon.

## Download

<a href="https://github.com/PMK/week_calendar/releases"><img src="https://github.com/machiav3lli/oandbackupx/raw/034b226cea5c1b30eb4f6a6f313e4dadcbb0ece4/badge_github.png" alt="Download APK via GitHub" width="180" /></a> <a href="https://apps.obtainium.imranr.dev/redirect?r=obtainium://add/https://github.com/PMK/week_calendar"><img src="https://raw.githubusercontent.com/ImranR98/Obtainium/main/assets/graphics/badge_obtainium.png" alt="Download APK via Obtainium" width="180" /></a> <a href="https://zapstore.dev/apps/com.pmk.week_calendar"><img src="https://zapstore.dev/public/get-it-on-zapstore.svg" alt="Download APK via Zapstore" width="180" /></a> 

<img src="https://raw.githubusercontent.com/pmk/week_calendar/main/fastlane/metadata/android/en-US/images/phoneScreenshots/1.png" alt="Week view in the Light theme with tasks, birthdays, note icons and 2-line event names" width="210" /> <img src="https://raw.githubusercontent.com/pmk/week_calendar/main/fastlane/metadata/android/en-US/images/phoneScreenshots/2.png" alt="Rows week layout with compact margins in the Forest Night theme" width="210" /> <img src="https://raw.githubusercontent.com/pmk/week_calendar/main/fastlane/metadata/android/en-US/images/phoneScreenshots/3.png" alt="Event search highlighting a result in the Noderunners theme" width="210" /> <img src="https://raw.githubusercontent.com/pmk/week_calendar/main/fastlane/metadata/android/en-US/images/phoneScreenshots/4.png" alt="Settings overview in the Arctic theme" width="210" /> <img src="https://raw.githubusercontent.com/pmk/week_calendar/main/fastlane/metadata/android/en-US/images/phoneScreenshots/5.png" alt="Home screen widgets and the launcher icon showing the week number" width="210" /> <img src="https://raw.githubusercontent.com/pmk/week_calendar/main/fastlane/metadata/android/en-US/images/phoneScreenshots/6.png" alt="ICS subscriptions overview in the High contrast theme" width="210" />

## Features

- **Week view**: all seven days on one screen, as two columns (3 + 4 days) or one row per day.
- **Your calendars, synced**: reads and writes the calendars already on your phone. Events are saved to Android's calendar storage and uploaded by your sync app right away; nothing is kept only in the app.
- **Create, edit, copy, move, delete**: tap a day to add an event, tap an event to edit it. Long-press an event to copy or move it to another day, or delete it (with confirmation). Repeating events and alerts are supported. Read-only calendars (e.g. holidays) are view-only.
- **Birthdays**: optional, from your synced contacts, with age.
- **Tasks**: optional, CalDAV tasks synced by DAVx⁵ into [Tasks.org](https://tasks.org/) or OpenTasks show on their due date; tap to tick one off.
- **Search**: pull down on the week to search nearby weeks.
- **Week number in the app icon**: optional.
- **Personal**: Monday or Sunday week start, 6 themes, 4 text sizes, end times on or off, default alert.
- **Pull to refresh** in Settings to sync all calendar accounts.
- **Widgets**: *Up next* (1x1 and wider) shows the week number and your next item and, when wide, tomorrow. *Week view* (2x1 and bigger) shows the week as a strip of days or, made taller, a compact week grid. *Calendar* (2x1 and bigger) shows a month, an agenda, or today and tomorrow. Choose calendars per widget. Widget colors follow the system light/dark mode and, on Android 12+, the wallpaper-based system colors.

### Supported sync apps

Google Calendar, Samsung Calendar, Outlook / Exchange / Office 365 and any CalDAV server via [DAVx⁵](https://www.davx5.com/). Calendar colors come from your account; change them there.

### Permissions

| Permission | Why |
| --- | --- |
| Calendar (read/write) | Show, create and change events |
| Contacts (read) | Birthdays, only when turned on |
| Tasks (read/write) | Tasks.org / OpenTasks tasks, only when turned on |
| Internet | Download ICS subscriptions, only when you add one |
| Sync stats | Wait for a refresh to finish |
| Vibrate | Feedback on pull to refresh and long-press |
| Run at startup | Keep the week number icon current |

## Development

Behavior and screen contract are documented in [AGENTS.md](AGENTS.md).

### Install dependencies

```
flutter pub get
```

### Analyze and test

```
flutter analyze
flutter test --coverage
```

### Build APK

```
flutter clean
flutter build apk
```

### Sign and verify

See https://randombits.dev/articles/android/signing-with-cmd

## License

GNU AGPL v3
