# Beginner Guide — Firebase One-Click Kit

> Written **exactly as you see it on screen**, so even first-time computer users can follow along.
> Hard words are explained **in parentheses**.
> 🇬🇧 English. **한국어 → [사용설명서.md](./사용설명서.md)**

---

## 📖 Order of this guide

- 0. Before you start (just one thing)
- 0-1. When a file won't open (unblock the download)
- 1. Install
- 2. Login
- 3. Prepare your project
- 4. Publish to the internet (Deploy)
- 5. Uninstall
- 6. When an error happens
- 7. FAQ

---

## 0. Before you start (just one thing)

Double-click **`시작하기.bat`** (Start Here) in the folder.
A **dashboard window** opens; the **지금 할 일** (next step) band shows the button to press.

> A black window that appears briefly and closes is normal.
> The dashboard is **Korean only**. For English text, type `cmd /k RUN.bat --classic` in the folder's address bar and press Enter, then use the numbered menu.

---

## 0-1. When a file won't open or "protected" warning appears (unblock the download)

Windows may **lock** files downloaded from the internet for safety. Just unblock them.

- **Way 1 (easiest):** **before** extracting, right-click the received zip → **Properties → check 'Unblock' at the bottom → OK**, then extract.
- **Way 2:** right-click `시작하기.bat` → **Properties → check 'Unblock' → OK**, then double-click.
- If a blue **"Windows protected your PC"** window appears → **More info → Run anyway**.

> Once `시작하기.bat` runs, the rest of the files in the folder are **unblocked automatically.** (So usually you only deal with this once.)

---

## 1. Install (just once)

1. Double-click `INSTALL.bat` → the window opens and **installation starts right away.** (From `시작하기.bat`, press **설치하기** once.)
2. **Don't close it; wait** (1–3 minutes).
3. **설치가 끝났어요** (install finished) means it succeeded.

**Node.js (the engine) is missing?** It is installed too, without asking.
If a Windows **permission window** appears once, press **[Yes]**.

---

## 2. First use — Login (connect your Google account)

1. After install the **login window opens by itself.** (Later: the **로그인** card.)
2. Answer the two English questions with **Y or N** and Enter
3. A web browser opens → **sign in with your Google account**
4. On success the black window closes itself, and the dashboard shows you are logged in.

> You only log in once. It's remembered afterward.

---

## 3. Prepare your project (needed before deploy)

Order matters: **Login → Create project → Deploy**

1. **새 프로젝트 만들기** (create project) card — a black window opens
2. When English questions appear, pick with **arrow keys (↑↓) and spacebar**, then **Enter**
3. **프로젝트 고르기** (pick project) card — click the project to use

---

## 4. Publish to the internet (Deploy) — caution!

> Deploy = making your app **public on the internet for everyone to see**.

1. **Check on your own PC first:** the **내 PC에서 실행** card → open the address shown in the black window in your browser → press **Ctrl + C** in the black window to stop
2. Press the **전부 배포** (deploy everything) card
3. Check the **target project** on the confirm screen and **press one button** (it uploads only to the project shown there)
> If there's no project config (`firebase.json`), the kit **blocks it** and tells you to create a project first.

---

## 5. Uninstall (remove)

1. Double-click `UNINSTALL.bat` (or the **제거하기** card)
2. **Press one button** on the confirm screen
3. It is cleanly removed.

A settings copy is kept **only if you ask** (checkbox on the confirm screen / `B` in the black window). It is saved as `firebase-tools.json.backup` in `firebase-kit-backup` inside your user folder, and earlier copies get a number such as `.backup2`. It **contains login data — do not share it.**

**Rest assured:** even after removal,
- your **code files** stay,
- **Node.js** stays,
- your **data on Google's servers** stays.

---

## 6. When an error happens (don't panic)

| If you see this | Do this |
|---|---|
| File won't open / **"Windows protected your PC" / blocked** | See **0-1. unblock the download** above (right-click → Properties → Unblock) |
| `firebase ... not found` (installed but not found) | Close all windows and run `시작하기.bat` in a **fresh window** |
| `Can not reach the internet` | Check Wi-Fi/internet and retry |
| `Install did not work` | Open **`firebase_install.log`** in the folder and read the last line (antivirus / corporate network blocking is common) |
| A black window appears instead of the dashboard | Use the numbered menu; it does the same things |
| Typed a wrong menu number | It just returns to the menu. No worries |
| **"대시보드와 연결이 끊겼어요"** (dashboard disconnected) | Close the window and run the bat file again |
| Deploy fails | Check **login** in the status chips → **pick project** → try again |
| Fails at once and the folder name has `!` or `%` | Remove that character from the folder name and try again |

---

## 7. FAQ

**Q. Do I need to memorize commands?**
A. No. Just click. (Advanced users can use the "type your own" card.)

**Q. Does it cost money?**
A. This kit is free. But heavy Firebase usage may incur Google charges — check the Google console. (This kit is unrelated to fees.)

**Q. What if I press something wrong?**
A. Risky actions (deploy, remove) always **ask once more.** You can just close the window.

---

> For more reference (file locations, command table, license), see **[README.en.md](./README.en.md)**.
