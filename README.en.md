# Firebase One-Click Kit (Firebase CLI One-Click Kit)

> Install, use, and remove Google's **Firebase CLI (firebase-tools)** with **a few clicks** — built for **absolute beginners**.
> You don't need to know a single command. A Korean-first guide tells you **"the one number to press now."**
>
> 🇬🇧 This is the English document. **한국어 → [README.md](./README.md)**

---

## 📖 Table of Contents

1. [What is this?](#1-what-is-this)
2. [⚡ Quick Start (3 steps)](#2--quick-start-3-steps)
3. [Prerequisites / Required Programs](#3-prerequisites--required-programs)
4. [How to Download](#4-how-to-download)
5. [How to Install](#5-how-to-install)
6. [How to Run & Use](#6-how-to-run--use)
7. [How It Works](#7-how-it-works)
8. [📂 File & Document Locations](#8--file--document-locations)
9. [⌨️ Commands (menu number ↔ real command)](#9-️-commands-menu-number--real-command)
10. [🛟 Troubleshooting](#10--troubleshooting)
11. [🔐 Safety & Permissions](#11--safety--permissions)
12. [❓ FAQ](#12--faq)
13. [📜 License · Copyright · Commercial Use](#13--license--copyright--commercial-use)

---

## 1. What is this?

- **Firebase** = Google's **toolkit for building apps** — host a website on the internet, store data, add sign-in, and more.
- **firebase-tools** = the **program (CLI) that controls Firebase from your PC**.
- **This kit** = a Korean-first helper that lets **beginners install, use, and remove** firebase-tools **with clicks only**.

> One-line summary: **Double-click `시작하기.bat` (Start Here) → press the "지금 할 일" (next step) button in the dashboard window.** That's it.
>
> ⚠️ The dashboard window is **Korean only**. For the English black-window menu, type `cmd /k RUN.bat --classic` in the address bar of the kit folder and press Enter (same for `INSTALL.bat` and `UNINSTALL.bat`).

---

## 2. ⚡ Quick Start (3 steps)

| Step | What | How |
|---|---|---|
| **1** | Open the kit | Double-click **`시작하기.bat`** → a **dashboard window** opens |
| **2** | Install | Press **설치하기** (Install) once. Node.js is installed too if missing |
| **3** | Log in | A **login window opens right after install** → sign in with Google |

> The **지금 할 일** (next step) band at the top always shows which button to press.

---

## 3. Prerequisites / Required Programs

| Item | Required? | Notes |
|---|---|---|
| **Windows 10 / 11** | ✅ Required | This kit is for Windows only. |
| **Internet connection** | ✅ Required | Needed for install, login, and deploy. |
| **Edge or Chrome** | For the dashboard | Windows ships with Edge. If neither can be opened, the black-window mode opens instead. |
| **Node.js** 22 or newer (includes npm) | ✅ Required | The **engine** firebase-tools runs on. **You don't need it beforehand** — the installer **offers to install it automatically.** |
| **Google account** | Required to use | Needed for login / projects / deploy. (Not needed just to install.) |

> When you open `시작하기.bat`, the top of the window automatically shows whether Node.js, Firebase, and login are ready.

---

## 4. How to Download

1. On the kit's GitHub page, click the green **`< > Code`** button → **`Download ZIP`**.
2. **Right-click the zip → Extract All**.
3. When you see `시작하기.bat` inside the extracted folder, you're ready.

> ⚠️ **If a downloaded file is blocked (important):** Windows may lock files downloaded from the internet for safety.
> - **Easiest:** **before** extracting, right-click the zip → **Properties → check 'Unblock' at the bottom → OK**, then extract.
> - If a blue **"Windows protected your PC"** window appears → **More info → Run anyway**.
> - Once `시작하기.bat` runs once, **the rest of the files in the folder are unblocked automatically.**

---

## 5. How to Install

1. Double-click **`INSTALL.bat`** → the dashboard opens and **installation starts right away.** (From `시작하기.bat`, press **설치하기** once.)
2. **Do not close the window; wait 1–3 minutes.** An install cannot be stopped half way.
3. **설치가 끝났어요** (install finished) means success. If you are not logged in, the login window opens next.

**Node.js (the engine) is missing?** It is installed too, without asking.
→ A Windows permission window may appear once (for Node) → **[Yes]**. It's safe.

> 💡 Install needs **no administrator rights**, because firebase-tools installs into **your own user folder** (Node.js is the only exception).

---

## 6. How to Run & Use

Double-click **`시작하기.bat`** (or `RUN.bat`) and click the card you need.

### First-time order (workflow)

```
Login  ->  Create project  ->  Pick project  ->  Run on my PC (check)  ->  Deploy (publish online)
```

1. **Login:** a black window opens → answer two English questions with **Y or N** → **sign in with your Google account** in the browser. The black window closes itself on success.
2. **Create project:** in the black window use **arrow keys (↑↓) + spacebar**, then **Enter**.
3. **Pick project:** just click it in the list.
4. **Run on my PC (check before publishing):** the **내 PC에서 실행** card → open the address shown in the black window in your browser → press **Ctrl + C** in the black window to stop.
5. **Deploy:** check the target project on the confirm screen and **press one button.** Your app goes **public**. The dashboard uploads **only to the project shown on that screen.**

---

## 7. How It Works

```
시작하기.bat / INSTALL.bat / RUN.bat / UNINSTALL.bat
        │
        └─> lib\dash_launch.ps1 ──> lib\dash_server.ps1 (a small server inside your PC only)
                                          │
                                          └─> lib\dashboard.html (the window, in Edge or Chrome)

If the dashboard cannot open -> the previous black window opens instead.
```

- The server listens only on **your own PC (127.0.0.1)** and stops when you close the window.
- **Prefer the black window?** Use `--classic` (see the top of this document).

---

## 8. 📂 File & Document Locations

### Files inside the kit

| File | Role |
|---|---|
| **`시작하기.bat`** | Opens the dashboard. **Start here.** |
| `INSTALL.bat` | Double-click starts the install |
| `RUN.bat` | Double-click opens the dashboard; `--classic` gives the 25-menu |
| `UNINSTALL.bat` | Double-click shows the remove confirm screen (keeps your code) |
| `lib\dash_launch.ps1` · `lib\dash_server.ps1` · `lib\dashboard.html` | The dashboard |
| `lib\start.ps1` | Previous Korean guide, used if the dashboard cannot open |
| `tests\` | Automated tests for developers (not needed to use the kit) |
| `README.md` / `README.en.md` | Documentation (KO/EN) — this file |
| `사용설명서.md` / `GUIDE.en.md` | Beginner guide (KO/EN) |
| `LICENSE` / `NOTICE` | License · copyright notices |

### Locations the kit creates/uses (reference)

| What | Location |
|---|---|
| firebase-tools install folder | `C:\Users\<you>\AppData\Roaming\npm` (your folder; no admin) |
| Login data | `C:\Users\<you>\.config\configstore\firebase-tools.json` |
| Install log | `firebase_install.log` inside the kit folder (`%TEMP%` if the folder is not writable) |
| Uninstall log | `firebase_uninstall.log` inside the kit folder (`%TEMP%` if the folder is not writable) |
| Settings copy (only if you ask) | `C:\Users\<you>\firebase-kit-backup\firebase-tools.json.backup`; earlier copies as `.backup2`, `.backup3` … (outside the kit folder) |

---

## 9. ⌨️ Commands (menu number ↔ real command)

You **don't need to memorize commands.** Just click and the kit runs it for you. (The numbers are the `--classic` menu numbers.) The table below is just so you know what runs underneath.

| Menu | What it does | Real command |
|---|---|---|
| 1 | Login | `firebase login` |
| 2 | Logout | `firebase logout` |
| 3 | Who is logged in | `firebase login:list` |
| 4 | Re-login | `firebase login --reauth` |
| 5 | Update the tool | `npm install -g firebase-tools` |
| 6 | Show version | `firebase --version` |
| 7 | Node/npm versions | `node -v` / `npm -v` |
| 8 | Check for new version | `npm view firebase-tools version` |
| 9 | Create a project | `firebase init` |
| 10 | List my projects | `firebase projects:list` |
| 11 | Pick a project | `firebase use <ID>` |
| 12 | Current project | `firebase use` |
| 13 | Run app on my PC | `firebase serve` |
| 14 | Test emulators | `firebase emulators:start` |
| 15 | Deploy everything | `firebase deploy` |
| 16 | Deploy hosting only | `firebase deploy --only hosting` |
| 17 | Deploy functions only | `firebase deploy --only functions` |
| 18 | List hosting sites | `firebase hosting:sites:list` |
| 19 | Functions logs | `firebase functions:log` |
| 20 | All commands help | `firebase --help` |
| 24 | Where is firebase | `where firebase` |
| 25 | Run your own command | `firebase <your input>` |

> Advanced users can use **menu 25** to type whatever goes after `firebase` and run any command (e.g., `apps:list`).

---

## 10. 🛟 Troubleshooting

| Screen / situation | What to do |
|---|---|
| File won't open / **"Windows protected your PC" / blocked** | Windows locked the downloaded file. **Right-click → Properties → check 'Unblock' → OK** (see section 4) |
| **`firebase ... not found`** (installed but not found) | Close **all** windows and run `시작하기.bat` in a **fresh window** (Windows needs a new window to see the new program) |
| **`Can not reach the internet`** | Check Wi-Fi/internet and retry. On work/school networks, ask IT |
| **`Install did not work`** | Open **`firebase_install.log`** in the folder and read the last line (antivirus / corporate network blocking is common) |
| Scary English black window | **It's normal.** Don't close it; answer its questions |
| A black window appears instead of the dashboard | Edge/Chrome could not be opened. Use the numbered menu; it does the same things |
| Typed a wrong menu number | It just returns to the menu. No worries |
| **"대시보드와 연결이 끊겼어요"** (dashboard disconnected) | Close the window and run the kit's bat file again |
| Deploy or project list fails | Check **login** in the status chips → **pick project** → try again |
| Install/uninstall fails at once and the folder name has `!` or `%` | Remove that character from the folder name and run again |

---

## 11. 🔐 Safety & Permissions

- **No administrator rights are needed for install or uninstall.** firebase-tools is installed/removed only in **your user folder** (`AppData\Roaming\npm`), so no Yes/No admin popup appears.
  - Exception: only when **Node.js is missing and auto-installed** may a Windows permission window appear once (to install the engine) → **[Yes]**, it's safe.
- **Deploy** and **uninstall** ask for **one confirmation** (dashboard: one button / black window: `Y` + Enter; Enter alone cancels).
- **Uninstall** keeps **no settings copy** unless you ask (dashboard: checkbox / black window: `B` + Enter). The copy is saved in `firebase-kit-backup` in your user folder (outside the kit folder, so a deploy cannot pick it up). If an older version left a `firebase-tools.json.backup*` in the kit folder, move or delete it. The copy (`firebase-tools.json.backup`, earlier ones `.backup2` …) **contains login data — do not share it.**
- **Uninstall** keeps **your code files, Node.js, and your data on Google's servers** intact. It removes firebase-tools and its settings/cache, and also empties the npm temporary cache.

---

## 12. ❓ FAQ

**Q. Do I need to memorize commands?**
A. No. Just click. (Advanced users can open the "type your own" card.)

**Q. Does it cost money?**
A. This kit is **free** and unrelated to fees. However, **Firebase itself** may incur Google charges (Blaze plan) with heavy usage — check the Google console.

**Q. What if I press something wrong?**
A. Risky actions (deploy, remove) always **ask once more.** You can just close the window.

**Q. Do I always need the internet?**
A. For install, login, and deploy, yes. Some things (like checking an installed version) work offline.

---

## 13. 📜 License · Copyright · Commercial Use

> This section is written to a **strict standard**. Please review before use.

### This kit
- **License: Apache License 2.0** — see [`LICENSE`](./LICENSE) in this folder for the full text.
- **Copyright: © 2026 SoDam AI Studio.**
- Apache-2.0 **permits commercial use, modification, and redistribution.** It is provided **AS-IS, without warranty**; you are responsible for your use (LICENSE sections 7–8).

### External program this kit helps you install/use
- **firebase-tools (Firebase CLI)** — **License: MIT License**, **Copyright: © Google LLC.**
  Source: <https://github.com/firebase/firebase-tools> (this kit only **installs it from the public npm registry**; it does not include or redistribute the code.)
- **Node.js** — a trademark of the OpenJS Foundation. Source: <https://nodejs.org/>

### Trademark · non-affiliation notice
- This kit is an **independent helper** and is **NOT affiliated with, endorsed by, or sponsored by Google, Firebase, or the OpenJS Foundation.**
- **"Firebase" and "Google"** are trademarks of Google LLC.

### Note on commercial use
- **This kit:** commercial use is allowed under Apache-2.0.
- **Firebase service itself:** Google's **terms and pricing** apply separately based on usage. For commercial use, review [Firebase pricing](https://firebase.google.com/pricing) and [Google's terms](https://firebase.google.com/terms) directly. **This kit takes no responsibility for that.**

---

## 14. 🧰 Development · Operations · Security Notes

- **Environment variables:** **None** to set. The kit only uses Windows defaults (`%APPDATA%`, `%USERPROFILE%`). (No API key needed up front — login is done via the browser.)
- **Build:** **No build step.** Everything runs directly as `.bat` / `.ps1` scripts.
- **Test / verify:** developers run `powershell -NoProfile -ExecutionPolicy Bypass -File tests\dashboard.tests.ps1` (it uses fake tools, so nothing is really installed or deployed). Users run `시작하기.bat`; if the status chips correctly show Node/Firebase/login state, it works. After install, verify with `firebase --version`.
- **Deployment:** the kit itself has nothing to deploy (it is a program you download as a ZIP). To publish your own app, follow steps 4–5 in [6. How to Run & Use](#6-how-to-run--use).
- **Security:** No admin rights required, no external server, no secrets/keys included (local only). The install log (`firebase_install.log`) is not committed (handled by .gitignore).
- **Operations:** Update the tool with the dashboard update card (black-window menu **5**). On problems, check the last line of `firebase_install.log`. A deploy longer than 30 minutes is stopped (use black-window menu **15** then).

---

<sub>This kit is an unofficial helper for installing/using Google's firebase-tools (MIT). Not affiliated with Google or Firebase.</sub>
