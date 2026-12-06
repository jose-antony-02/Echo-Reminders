# Echo Reminders

A small reminder app for Windows. It sits next to the clock and pops up a reminder
at the time you choose, and keeps reminding you until you click **Done**.

![Echo Reminders main window](docs/images/main-window.png)

## Why we built it

We check in and out of Zoho People by hand every day, and we kept forgetting.
Automating the check-in itself wasn't possible (see [Zoho API experiment](#zoho-api-experiment)),
so we built the next best thing: a reminder that doesn't let you forget.

It turned out to be useful for much more than Zoho, so it became a general reminder tool:
weekly tasks, monthly deadlines, one-off dates months away, and yearly renewals.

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

1. Get the files: on GitHub click **Code > Download ZIP** and unzip it, or `git clone` the repo.
2. Put the folder somewhere it can stay, for example `Documents\Echo-Reminders`.
   Windows starts the app from this folder every time you log in, so don't leave it in Downloads.
3. Open PowerShell in that folder (in File Explorer, type `powershell` in the address bar and press Enter) and run:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\Reminders\install.ps1
   ```

That's it. The settings window opens straight away, and from now on the app starts by itself when you log in.
You will see a small **(i)** icon near the clock.

To open the settings window later: double-click the **(i)** icon, or search **Echo Reminders** in the Start menu.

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
- **Pause for today** - no pop-ups until tomorrow. Also on the right-click menu of the **(i)** icon.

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

Nothing is sent anywhere. The app only opens the links and files you put in your own reminders.
Sharing the program folder never shares your reminders; a new person always starts with an empty list.

## Troubleshooting

**A reminder didn't pop up**

1. Is the **(i)** icon near the clock? If not, start the app from the Start menu (**Echo Reminders**).
2. Open the main window and look at the reminder: is it **On**? What does **Today** say?
3. Is **Pause for today** ticked?
4. Is **Times are in** the time zone you meant?
5. Was the laptop locked? Pop-ups wait until you unlock.
6. Still stuck? Look at `%LOCALAPPDATA%\EchoReminders\log.txt`. Every pop-up, Done, snooze and change is written there.

**It pops up at the wrong time** - check **Times are in**. A laptop set to Gulf time with reminders meant for India time is the usual cause.

**I moved the folder** - run the install command again from the new place.

**PowerShell says running scripts is disabled** - use the command exactly as shown above; `-ExecutionPolicy Bypass` allows it for this one run.
If your company has blocked even that, your IT team will need to allow it.

## Update or uninstall

**Update** to a newer version: replace the files (download again, or `git pull`) and run the install command again. Your reminders are kept.

**Uninstall:**

```powershell
powershell -ExecutionPolicy Bypass -File .\Reminders\install.ps1 -Uninstall
```

This stops the app and removes it from startup and the Start menu. Your reminders stay in `%LOCALAPPDATA%\EchoReminders`;
delete that folder too if you want them gone.

---

## For developers

### What's in the repo

```
Reminders/
  EchoReminders.ps1          the app: tray icon, pop-ups, main window, Add/Edit window
  install.ps1                startup + Start menu shortcuts (-Uninstall removes them)
  tests/
    test_schedule_logic.ps1  scheduling rules with a fake clock
    test_windows.ps1         drives the real windows on temporary data
docs/
  make_screenshots.ps1       makes the pictures in this README
  images/
ZohoCheckin/
  setup.ps1                  Zoho API experiment (parked, see below)
```

### How it works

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

### Zoho API experiment

`ZohoCheckin/setup.ps1` was the first idea: check in and out of Zoho People automatically through its attendance API.
The script creates the API login (a Zoho Self Client token) and stores it encrypted for your Windows account in `%USERPROFILE%\.echo\zoho.json`.

The login works, but every attendance call returned **403 Forbidden**. Most likely our Zoho People setup doesn't let
employees use the attendance API, which only a Zoho admin could change. So the project became a reminder app instead.
The script is kept in case API access is ever opened up.

---

Built by Jose Antony.
