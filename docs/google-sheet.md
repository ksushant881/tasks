# Your habits in a Google Sheet

Your sheet and the Tasks app stay in step, every 15 minutes:

- **Habits come from the sheet.** Each column is a habit. Add a column and the habit appears in the app.
- **Ticks come from the app.** Tick a habit on your phone and an `x` appears in the sheet.

Set it up once, on a computer. It takes about ten minutes. You need the **server address** and a **sheet token** from the person who runs the server. The token is like a password: don't paste it anywhere except where step 3 asks for it.

## 1. Add the script

1. Open [sheets.new](https://sheets.new) for a new sheet and give it a name.
2. Choose **Extensions > Apps Script**. A new tab opens with a few lines of code.
3. Delete those lines. Open [Code.gs](../sheets/Code.gs), copy everything, and paste it there.
4. Click the **Save** icon, then close the Apps Script tab.
5. Reload the sheet. After a few seconds there is a new menu, **Tasks**, next to Help.

## 2. Allow it to run

1. Choose **Tasks > Set up**. Google asks for permission. Click **OK** and choose your account.
2. Google shows **"Google hasn't verified this app"**. It says that for every script that is not in its store, also for your own. Click **Advanced**, then **Go to ... (unsafe)**. Only do this for a script you pasted yourself.
3. Click **Allow**. The script may change your spreadsheets, contact the Tasks server, and run on a timer. It only uses this one sheet.
4. If nothing happens after that, choose **Tasks > Set up** again.

## 3. Connect it

1. Enter the server address, for example `https://tasks.example.com`.
2. Enter the sheet token. It is stored in this script's settings, not in the sheet. Anyone you allow to **edit** the sheet can open the script and read it, so share the sheet as **Viewer** only.

## 4. Add your habits

1. In the new **Habits** tab, insert a column between `Date` and `Notes` for each habit, and write its name in the first row.
   - A name that starts with `No`, such as `No sugar`, is ticked every day until you untick it.
   - A name with `weight` in it, such as `Weight (kg)`, asks for a number instead of a tick.
2. Choose **Tasks > Sync now**. It should say "Synced with the Tasks app."
3. Open the app and tap the sync icon. Your habits are there.

## Good to know

- Tick in the app, not in the sheet. A tick typed into the sheet disappears at the next sync.
- `Notes` is yours. The script never changes it, or any other tab.
- Renaming a column makes a new habit. The old one leaves the app, but its ticks stay on the server. Rename the column back and they return.
- Deleting a column removes the habit from the app. If all habit columns are gone, the script stops and changes nothing.
- Keep the `Date` column and its dates as they are (`2026-12-25`). You can sort the rows.

## When something is wrong

Choose **Tasks > Sync now** to see the reason.

| Message | What to do |
| --- | --- |
| the server does not know this token | Choose **Tasks > Set up** and enter the token again, or ask for a new one. |
| the server answered 5xx | The server has a problem. The script tries again by itself. |
| Columns "..." and "..." are the same habit | Rename or delete one of the two. |
| The first row needs a "Date" column | Write `Date` in the first row again, above the dates. |

To stop syncing, open **Extensions > Apps Script > Triggers** (the clock icon) and delete the trigger.
