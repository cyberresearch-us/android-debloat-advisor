# TCL Smart TV Pro — command examples

26 November 2026. Wireless ADB, Android 14, build `UTT2.250416.001`, model Smart TV Pro (`G08_4K_US`).

The raw transcript, including the TV address, is in the gitignored log `sessions/2026-11-26-tcl-smart-tv-pro.log`. The blocks below are that transcript with the serial written as `SERIAL`. They are the examples for a later Google TV pass.

Final state: `com.tcl.browser` and `com.google.android.youtube.tv` are not in `pm list packages`. Both remain in `pm list packages -u`. The owner looked at the set afterward and reported nothing unexpected.

## 09:16 — disable the browser

`pm list packages -d` before the command. The browser was not in it. YouTube on TV, the Play Store, and Prime Video were already disabled.

```text
package:com.android.vending
package:com.google.android.youtube.tv
package:com.amazon.amazonvideo.livingroom
```

```text
adb -s SERIAL shell pm disable-user --user 0 com.tcl.browser
```

```text
Package com.tcl.browser new state: disabled-user
```

`dumpsys package com.tcl.browser` after that command. The Play update (`8.25.020`) is the active record and moved to `enabled=3`. The factory record (`8.02.040`) stayed `enabled=0`.

```text
versionName=8.25.020_1fc3ef3_261105_gp
pkgFlags=[ SYSTEM HAS_CODE ALLOW_CLEAR_USER_DATA UPDATED_SYSTEM_APP LARGE_HEAP ]
User 0: installed=true hidden=false suspended=false enabled=3

versionName=8.02.040_70bd1f3_251020_tcl
pkgFlags=[ SYSTEM HAS_CODE ALLOW_CLEAR_USER_DATA LARGE_HEAP ]
User 0: installed=true enabled=0
```

```text
adb -s SERIAL shell pm list packages -d
```

```text
package:com.android.vending
package:com.tcl.browser
package:com.google.android.youtube.tv
package:com.amazon.amazonvideo.livingroom
```

That is the state the owner saw in the app list: the Browser still present, marked disabled. Undo for this state only:

```text
adb -s SERIAL shell pm enable com.tcl.browser
```

## 09:27 — failed uninstall, empty output is not success

The set was off. `adb` reported `device offline`. The package-list commands printed nothing. An empty listing was briefly mistaken for “the browser is gone.” It was not. The correction is in the log under `UNINSTALL NOT APPLIED`. Do not treat a blank `pm list packages` as proof unless `adb devices -l` shows `device` on the same connection.

## 09:50 — uninstall for user 0

The set was on again. `adb devices -l` showed `device product:G08_4K_US model:Smart_TV_Pro device:G08`.

Disabled list immediately before the uninstalls, same four packages as 09:21:

```text
package:com.android.vending
package:com.tcl.browser
package:com.google.android.youtube.tv
package:com.amazon.amazonvideo.livingroom
```

```text
adb -s SERIAL shell pm uninstall --user 0 com.tcl.browser
```

```text
Success
```

```text
adb -s SERIAL shell pm list packages com.tcl.browser
```

```text
(no output, exit 0)
```

```text
adb -s SERIAL shell pm uninstall --user 0 com.google.android.youtube.tv
```

```text
Success
```

```text
adb -s SERIAL shell pm list packages com.google.android.youtube.tv
```

```text
(no output, exit 0)
```

Installed-list check for either name:

```text
adb -s SERIAL shell pm list packages
```

No line contained `tcl.browser` or `youtube`.

Uninstalled-inclusive list. `-u` is what proves the factory copy is still on the image:

```text
adb -s SERIAL shell pm list packages -u com.tcl.browser
```

```text
package:com.tcl.browser
```

```text
adb -s SERIAL shell pm list packages -u com.google.android.youtube.tv
```

```text
package:com.google.android.youtube.tvmusic
package:com.google.android.youtube.tv
```

`com.google.android.youtube.tvmusic` is printed because this filter is a prefix. It was not in the installed list, and this session did not uninstall it.

Disabled list after both uninstalls. The two packages we removed are gone from it. Play Store and Prime Video were already disabled and were not touched:

```text
package:com.android.vending
package:com.amazon.amazonvideo.livingroom
```

`dumpsys package com.google.android.youtube.tv`:

```text
pkgFlags=[ SYSTEM HAS_CODE ALLOW_CLEAR_USER_DATA ALLOW_BACKUP ]
User 0: installed=false hidden=false suspended=false stopped=true notLaunched=true enabled=0
```

`dumpsys package com.tcl.browser` still prints two records. The updated record is `installed=false`. The factory record still says `installed=true`. The command that matches the app list is `pm list packages`, which did not list the browser.

```text
pkgFlags=[ SYSTEM HAS_CODE ALLOW_CLEAR_USER_DATA UPDATED_SYSTEM_APP LARGE_HEAP ]
User 0: installed=false hidden=false suspended=false stopped=true notLaunched=true enabled=0

pkgFlags=[ SYSTEM HAS_CODE ALLOW_CLEAR_USER_DATA LARGE_HEAP ]
User 0: installed=true hidden=false suspended=false stopped=false notLaunched=false enabled=0
```

Home screen was still installed (`pm path` returned the launcher APKs). `pm path com.android.settings` printed nothing and exited 1. This set’s Settings package is `com.android.tv.settings`, and that package was still in `pm list packages`, along with `com.android.systemui`, `com.tcl.tvinput`, `com.google.android.webview`, and `com.tcl.android.webview`.

Restore either app:

```text
adb -s SERIAL shell cmd package install-existing com.tcl.browser
adb -s SERIAL shell cmd package install-existing com.google.android.youtube.tv
```

The owner checked the picture after these commands and reported nothing unexpected.

## What the two states look like

| Command | App list | How to undo |
| --- | --- | --- |
| `pm disable-user --user 0` | Still listed, marked disabled. `enabled=3`. | `pm enable` |
| `pm uninstall --user 0` | Absent from `pm list packages`. Still present in `pm list packages -u`. Shell prints `Success`. | `cmd package install-existing` |

`-k` was not used. A factory reset, or anything that wipes `/data`, brings the system copies back.

Do not run `scripts/sync-rules.ps1`. `docs/data/rules.json` is the full copy the site loads. `data/rules.json` is the shorter copy. Sync would overwrite the full file.
