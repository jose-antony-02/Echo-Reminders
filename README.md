# Echo Reminders

A small reminder app for Windows. It sits next to the clock and pops up a reminder
at the time you choose, and keeps reminding you until you click **Done**.

![Echo Reminders main window](docs/images/main-window.png)

## Why we built it

Small things slip through the cracks: checking in and out at the start and end of the day,
sending the weekly update, submitting expense claims, renewing a licence or a visa months from now.
A calendar alert pops up once, gets dismissed, and is forgotten.

Echo Reminders is built to help us remember everything, big or small. A reminder comes back
until you mark it **Done**, it can wait months for a one-off date, and it repeats on its own
every week, month or year.

## What it does

- Pops up a reminder at a set time, with an **Open** button for a website or file
  (for example the Zoho People page)
- Keeps reminding every few minutes until you click **Done**, or stops at a time you set
- Repeats weekly, monthly, yearly, or just once on a date
- Never pops up while your laptop is locked; it waits until you are back
- Tells you the next day if you missed something (optional, per reminder)
- Works in your chosen time zone, whatever your laptop clock is set to
- Everything stays on your own laptop. No account, no internet needed, no admin rights

## What you need

- Windows 10 or 11
- Nothing else. It runs on Windows PowerShell, which every Windows laptop already has

## Install

1. **Download [EchoReminders.zip](download/EchoReminders.zip?raw=true)**.
2. Unzip it. You get a folder called **Echo Reminders**.
3. Open the folder and **double-click `Install.cmd`**.
   If Windows asks whether to run it, choose **Run** (or **More info**, then **Run anyway**).

That's it. The Echo Reminders window opens straight away, and from now on the app starts by itself when you log in.
The program is copied into your own app folder, so you can delete the zip and the unzipped folder afterwards.
You will see an orange **bell icon** near the clock. If you don't, click the small arrow (^) next to the clock: Windows sometimes tucks new icons in there. You can drag the bell out next to the clock so it is always visible.

The zip also has a short **How to install.txt** with these same steps.
For a printable version of this whole page, download the **[user guide (Word)](docs/Echo%20Reminders%20-%20User%20Guide.docx?raw=true)**.

If you cloned the repo instead, double-click `Reminders\Install.cmd`.

To open the settings window later: double-click the **bell icon**, or search **Echo Reminders** in the Start menu.

## Add your first reminder

Click **Add reminder** and fill in the form. Here is a Zoho check-in reminder:

![Adding a weekly reminder](docs/images/edit-weekly.png)

| Field | What it means |
|---|---|
| Name | Shown in bold at the top of the pop-up |
| Message | The text of the pop-up |
| Repeats | Weekly, Once, Monthly or Yearly (see below) |
| Start at | When the first pop-up comes |
| Stop at | Optional. After this time it stops reminding for the day. If not ticked, it keeps going until midnight |
| Remind again | How often it comes back until you click Done, or "Don't repeat" |
| Open button | Optional. A website (`https://...`) or a file to open from the pop-up |
| If I never click Done... | Next day, the first pop-up mentions that you missed this one |
| Switched on | Untick to keep the reminder but stop it from popping up |

Click **Preview pop-up** to see what it will look like, then **Save**.

### Repeats

| Option | You set | Example |
|---|---|---|
| Weekly | The days of the week | Zoho check-in, Sunday to Thursday |
| Once | A date | Licence renewal on 6 April 2027 |
| Monthly | A start date, and every 1, 2, 3 or 6 months | Expenses on the 25th of every month |
| Yearly | A date | Car insurance every 14 March |

For Once, Monthly and Yearly there are quick buttons: **Tomorrow, 1 week, 1 month, 3 months, 6 months, 1 year**.
The line under the date tells you in plain words what you picked, so you can check before saving:

![Adding a monthly reminder](docs/images/edit-monthly.png)

Good to know:

- **Monthly on the 29th, 30th or 31st** falls on the last day of shorter months, so February isn't skipped.
- **Yearly on 29 February** falls on 28 February in other years.
- **Once** reminders that you miss (laptop off that day) keep coming back on the following days until you click Done.
  After that they show as **Completed** and never come back.

## The pop-up

![A reminder pop-up](docs/images/popup.png)

| Button | What happens |
|---|---|
| Open | Opens the website or file you set. The pop-up stays, so you can click Done after |
| Snooze 10 min | Hides it for 10 minutes |
| Done | No more reminders for this one today (a Once reminder is finished for good) |

If you close the pop-up with the **x**, it comes back at the next "Remind again" time.

## The main window

| Column | Shows |
|---|---|
| On | On or Off |
| When | The days or date, for example `Sun to Thu`, `Monthly: 25th`, `Once: 06 Apr 2027` |
| Time | Start time, and stop time if set |
| Repeat | How often it reminds again |
| Opens | The website or file behind the Open button |
| Today | Where the reminder stands right now (see below) |

What **Today** can say:

| Today | Meaning |
|---|---|
| Later today | It will pop up later today |
| Pending | Due now, waiting for you to click Done |
| Snoozed | You snoozed it |
| Done | You clicked Done today |
| Missed | The stop time passed without Done |
| Next: Thu 10 Dec | Not today; this is the next day it comes |
| Completed | A Once reminder that is finished |
| Paused | You paused everything for today |
| Off | Switched off |

Buttons: **Add reminder**, **Edit**, **Switch on / Switch off**, **Delete**, **Preview pop-up**.
Select a reminder first; Edit, Switch, Delete and Preview are greyed out until you do.

Keyboard: **Enter** = Edit, **Space** = Switch on/off, **Delete** = Delete. Double-clicking a reminder opens it too.

At the bottom:

- **Times are in** - the time zone your reminder times follow. A new install uses your laptop's time zone.
- **Pause for today** - no pop-ups until tomorrow. Also on the right-click menu of the **bell icon**.

## Ideas for reminders

| Reminder | Repeats | Time | Remind again |
|---|---|---|---|
| Zoho check-in | Weekly, Sun to Thu | 09:00, stop 11:00 | Every 30 min |
| Zoho check-out | Weekly, Sun to Thu | 21:00, stop 23:00 | Every 30 min, tick "If I never click Done" |
| Weekly update | Weekly, Thu | 16:00 | Every 60 min |
| Expense claims | Monthly, 25th | 10:00 | Every 60 min |
| Licence or visa renewal | Once, a month before it expires | 10:00 | Every 60 min |
| Insurance renewal | Yearly | 09:30 | Don't repeat |

## Your data and privacy

Each person's reminders are kept on their own laptop, in `%LOCALAPPDATA%\EchoReminders`:

| File | What's in it |
|---|---|
| `reminders.json` | Your reminder list |
| `state.json` | What you marked Done or snoozed, and when each reminder last popped up |
| `log.txt` | A simple diary of what the app did. Useful when something looks wrong |
| `app\` | The installed copy of the program (replaced when you update) |

Nothing is sent anywhere. The app only opens the links and files you put in your own reminders.
Sharing the program folder never shares your reminders; a new person always starts with an empty list.

## Troubleshooting

**A reminder didn't pop up**

1. Is the orange **bell icon** near the clock (or under the small arrow (^) next to it)? If not, start the app from the Start menu (**Echo Reminders**).
2. Open the main window and look at the reminder: is it **On**? What does **Today** say?
3. Is **Pause for today** ticked?
4. Is **Times are in** the time zone you meant?
5. Was the laptop locked? Pop-ups wait until you unlock.
6. Still stuck? Look at `%LOCALAPPDATA%\EchoReminders\log.txt`. Every pop-up, Done, snooze and change is written there.

**It pops up at the wrong time** - check **Times are in**. A laptop set to Gulf time with reminders meant for India time is the usual cause.

**I moved or deleted the downloaded folder** - nothing to do. The app runs from its own copy in `%LOCALAPPDATA%\EchoReminders\app`.

**Windows says it protected your PC, or asks whether to run Install.cmd** - this is normal for files downloaded
from the internet. Choose **Run**, or **More info** then **Run anyway**.

**PowerShell says running scripts is disabled** - use `Install.cmd` rather than running the `.ps1` files directly;
it allows the app to run for your account only. If your company has blocked even that, your IT team will need to allow it.

## Update or uninstall

**Update** to a newer version: download the new zip, unzip it and double-click `Install.cmd`. Your reminders are kept.

**Uninstall:** Start menu > **Uninstall Echo Reminders** (or double-click `Uninstall.cmd` in the unzipped folder).
This stops the app and removes the program and its shortcuts.
Your reminders stay in `%LOCALAPPDATA%\EchoReminders`; delete that folder too if you want them gone.

---

## For developers

### What's in the repo

```
Reminders/
  EchoReminders.ps1          the app: tray icon, pop-ups, main window, Add/Edit window
  install.ps1                startup + Start menu shortcuts (-Uninstall removes them)
  Install.cmd, Uninstall.cmd double-click wrappers for install.ps1
  tests/
    test_schedule_logic.ps1  scheduling rules with a fake clock
    test_windows.ps1         drives the real windows on temporary data
download/
  EchoReminders.zip          what people download (built by tools/build_zip.ps1)
tools/
  build_zip.ps1              builds the zip from the Reminders folder
docs/
  make_screenshots.ps1       makes the pictures in this README
  images/
ZohoCheckin/
  setup.ps1                  Zoho API experiment (parked, see below)
```

### How it works

- `install.ps1` copies `EchoReminders.ps1` (and itself, for uninstalling) into `%LOCALAPPDATA%\EchoReminders\app` and points the shortcuts there,
  so the downloaded or cloned folder can move. **After changing the code, run `Install.cmd` to apply it to your own running copy.**
- One copy of `EchoReminders.ps1` runs per user, started at login. It is a hidden PowerShell process with a tray icon.
  Starting it again with `-Settings` asks the running copy to open its window.
- Every 30 seconds it reloads the list if the file changed, and shows any reminder that is due.
  Due means: switched on, falls on today, between start and stop time, not done or snoozed, and the repeat interval has passed.
- Each reminder has a `schedule` of `weekly`, `once`, `monthly` or `yearly`. `Test-ScheduledOn` decides whether a reminder falls on a given day.
- Times are read in the list's `timeZone`, not the laptop clock (`Get-Now`).
- A locked laptop is detected by the Windows lock screen process (`LogonUI`); nothing pops up while it runs.

### Run the tests

Run both after every change, before committing:

```powershell
powershell -ExecutionPolicy Bypass -File .\Reminders\tests\test_schedule_logic.ps1
powershell -STA -ExecutionPolicy Bypass -File .\Reminders\tests\test_windows.ps1
```

The first checks the scheduling rules with a fake clock. The second opens the real windows off-screen,
clicks buttons, fills in forms and checks that what the window shows always matches the saved file.
Both use their own temporary data and never touch your reminders. Each prints `N passed, 0 failed` at the end.

### Rules for changing the code

- **Keep the `.ps1` files plain ASCII.** Windows PowerShell 5.1 misreads other characters in files without a BOM.
- **All message boxes go through `Show-Message`.** The window test replaces it so it can answer them.
- **No tick boxes in the main list.** Windows' list control flips them on double-click and while drawing,
  which silently switched reminders off. On/off is a text column and a button.
- After changing how a window looks, run `docs\make_screenshots.ps1` (with `-STA`) to refresh the README pictures.
- **After any change to the app, rebuild the zip** and commit it with the change, so the download is never out of date:

  ```powershell
  powershell -ExecutionPolicy Bypass -File .\tools\build_zip.ps1
  ```

### Zoho API experiment

`ZohoCheckin/setup.ps1` tries a different approach for one task: checking in and out of Zoho People automatically
through its attendance API. The script creates the API login (a Zoho Self Client token) and stores it encrypted
for your Windows account in `%USERPROFILE%\.echo\zoho.json`.

The login works, but every attendance call returned **403 Forbidden**. Most likely our Zoho People setup doesn't let
employees use the attendance API, which only a Zoho admin could change. It is parked and kept in case API access is ever opened up;
a reminder does the job in the meantime.

---

Built by Jose Antony.
