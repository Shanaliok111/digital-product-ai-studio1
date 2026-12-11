# Digital Product AI Studio

Approval-based digital product research and creation workspace for Android + Web.

## Current MVP status

- FastAPI backend with SQLite project storage
- Manual research evidence capture (source URL, notes, observed demand/competition)
- Explicit approval gate before product drafting
- Product brief and draft generation endpoints
- PDF export for approved project drafts
- Flutter starter UI for Android + Web
- AI research/content generation is intentionally disabled until an OpenAI API key is configured. No fabricated research or pretend AI output is returned.

## Run the backend

```bash
cd backend
python -m venv .venv
# Linux/macOS: source .venv/bin/activate
# Windows: .venv\\Scripts\\activate
pip install -r requirements.txt
cp .env.example .env
uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
```

Open `http://127.0.0.1:8000/docs` for the API.

## Run Flutter

Install Flutter SDK, then:

```bash
cd flutter_app
flutter pub get
flutter run -d chrome   # Web
flutter run             # Android device/emulator
```

Set backend URL in `lib/config.dart`. For Android emulator use `http://10.0.2.2:8000`; for a physical phone use your computer's LAN IP. For Flutter Web use the backend URL reachable from the browser.

## Important limitations

- A live market research integration requires an external search/API provider and internet access.
- AI drafting requires the user's own API key and may incur provider charges. The app does not contain a bundled or shared key.
- Gumroad publishing is not automated in this MVP; it generates listing copy for review and manual upload.
- This is a starter MVP, not yet a production-hardened commercial app. Add authentication, encrypted secrets, backups, rate limits and deployment configuration before public launch.

## Build an Android APK with GitHub Actions (free-tier route)

This repository includes `.github/workflows/android-apk.yml`. It creates the missing Android/Web platform folders in the GitHub runner, builds a release APK, and uploads it as a workflow artifact.

1. Create a **new empty GitHub repository** (do not add a README, license, or `.gitignore` there).
2. On your computer, upload/push the contents of this project folder to that repository. The `.github/workflows/android-apk.yml` file must be included.
3. Open the repository's **Actions** tab. If GitHub asks, enable Actions for the repository.
4. Select **Build Android APK** and choose **Run workflow**. A push to `main` or `master` that changes `flutter_app/` also triggers it.
5. Wait for the run to finish with a green check. Open that run, scroll to **Artifacts**, and download `Digital-Product-AI-Studio-Android-APK`.

### Backend connection is separate from APK compilation

The APK is only the Flutter client. The FastAPI backend must be running at an internet-reachable HTTPS address for the app's project/research/draft/PDF features to work on a physical phone. To set that address, add a GitHub repository **Actions variable** named `STUDIO_API_BASE_URL` with the backend base URL (for example, `https://your-api.example.com`, without inventing or using that example as a real service). The workflow passes it into the Flutter build. If the variable is absent, the app keeps its development default (`10.0.2.2` on Android), which is intended for an Android emulator and will not normally connect to a backend on a physical phone.

This workflow does not deploy the backend, supply an AI API key, or add live market-search integration. AI drafting still requires a privately configured key on the backend. Do not commit `.env` files or API keys to GitHub.

### Current product scope

This is an early MVP, not the complete commercial product described in the master prompt. It currently provides manual research evidence capture, a product brief and approval gate, draft-generation endpoints, and PDF export. Live automated market research, complete eBook/EPUB production, polished printable templates, automated Gumroad publishing, authentication, and production hardening are not yet implemented. A successful APK build confirms compilation only, not those missing features or backend connectivity.
