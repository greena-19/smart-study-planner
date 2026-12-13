# Smart Study Planner

Smart Study Planner is a mobile app we developed for our Mobile Application Development course at Georgia State University. The main idea behind this project is to help students manage their assignments, exams and daily study time. Instead of just keeping a list of tasks, the app suggests which tasks to study first based on deadlines, difficulty, importance and available time.

## Team Members

- Greena Nisheethkumar Patel – Firebase integration, backend development, security rules, study scheduling and testing.
- Sai Anuradha Kappaganthula – Frontend development, UI design, navigation, dashboard and task screens.

We worked together on integration, documentation and presentation preparation.

## Features

- Sign up, login, Google Sign-In and password reset
- Add and manage courses and study tasks
- Edit, delete, complete and filter tasks
- View upcoming deadlines and progress on the dashboard
- Generate study plans based on available time
- Compare baseline and adaptive study recommendations
- Automatically update recommendations when tasks are completed or study time changes
- Record actual study time and use feedback to improve future estimates
- Save study plans and notification preferences

## Technologies Used

- Flutter and Dart
- Firebase Authentication and Cloud Firestore
- Firebase Cloud Messaging and Cloud Functions
- Firebase Remote Config, Analytics and Crashlytics
- Git and GitHub

We used a rule-based approach for our AI-assisted scheduler instead of an external AI API or a trained machine learning model.

## How to Run the Project

Make sure Flutter, Git and either Android Studio or Xcode are installed. Our development environment used Flutter 3.47.2 and Dart 3.13.2.

```bash
git clone https://github.com/greena-19/smart-study-planner.git
cd smart-study-planner
flutter pub get
flutter devices
flutter run
```

If the final merge is not complete, run `git checkout greena-backend` before installing dependencies. This branch contains the integrated frontend and backend.

The app is configured with the Firebase project `smart-study-planner-26`. To connect a different Firebase project, enable email/password and Google authentication, create a Firestore database and run:

```bash
flutterfire configure --project=YOUR_PROJECT_ID --platforms=android,ios
firebase deploy --only firestore:rules,firestore:indexes --project YOUR_PROJECT_ID
```

Firebase CLI and FlutterFire CLI are needed for these commands. Google Sign-In requires the appropriate Android signing fingerprints and iOS URL scheme. iOS push notifications also require APNs configuration.

## How the App Works

The Flutter screens handle user interaction. We separated the database operations into repositories and the scheduling logic into services so that the code is easier to maintain and test. Firestore streams keep the task list updated when data changes.

The main Firestore collections are:

| Path | Data stored |
| --- | --- |
| `users/{uid}` | Profile, role and preferences |
| `users/{uid}/courses/{courseId}` | Course name, color and term |
| `users/{uid}/tasks/{taskId}` | Title, course, deadline, duration, difficulty, importance and status |
| `users/{uid}/studyPlans/{planId}` | Date, available time, task IDs, study blocks, generation time and method |
| `users/{uid}/feedback/{taskId}` | Estimated and actual study time, course and recommendation acceptance |
| `users/{uid}/statistics/progress` | Total, completed and pending tasks and completion percentage |

We added composite indexes for task status, course and study plan method filters.

## AI-Assisted Study Planning

We implemented two scheduling methods:

**Baseline:** Ranks pending tasks using deadlines, importance and difficulty, then assigns study time until the available time is used.

**Adaptive:** Also considers whether tasks fit the remaining time and adjusts estimated durations using previous study feedback. For example, if a student usually takes 90 minutes to complete a 60-minute task in a course, the scheduler can use that information when planning future tasks. Accepted feedback produces a course-specific adjustment factor between 0.5 and 2.0.

Both methods exclude completed tasks, avoid duplicate task IDs and stay within the available study time. A task can receive a partial study block if there is not enough time to finish it.

For our graduate-level extension, we implemented adaptive rescheduling when tasks are completed or available time changes. We also added a Remote Config flag (`adaptive_scheduling_enabled`) that allows the app to switch to the baseline method. The scheduler runs locally, so no study records are sent to an external AI provider.

## Evaluation Results

We compared both methods using 12 synthetic scenarios, including conflicting deadlines, limited time, overdue tasks, empty task lists, missing estimates and personalized study durations.

| Metric | Baseline | Adaptive |
| --- | ---: | ---: |
| Average deadline-weighted task completion | 54.17% | 62.50% |
| Feasible schedules | 12/12 | 12/12 |

The adaptive method improved the average completion score by 8.33 percentage points. The improvement came from one scenario involving slower-than-estimated study time. The other 11 scenarios had equal completion scores. Both methods stayed within the available time in every scenario.

These results are based on synthetic data, not actual student workloads. The recorded execution times are from individual runs and are not a detailed performance benchmark.

The results are available in `evaluation/scheduler_results.csv`.

## Testing

Run the Flutter tests using:

```bash
flutter analyze
flutter test
```

Our development test suite reported 30 passing tests, covering scheduling, feedback-based estimation, evaluation and a widget test.

To reproduce the scheduling evaluation:

```bash
flutter test test/scheduler_evaluation_test.dart
```

We also added 15 Firestore security test cases covering authorized access, unauthorized access, cross-user data protection, invalid inputs and protection of server-generated statistics. To run them, install Node.js, npm, Firebase CLI and Java 21, then use:

```bash
npm ci --prefix security-tests
firebase emulators:exec --only firestore --project demo-smart-study-planner "node --test security-tests/firestore.test.cjs"
```

Check the test output for the final pass/fail count.

To test the Cloud Functions locally:

```bash
npm ci --prefix functions
firebase emulators:start --only auth,firestore,functions --project smart-study-planner-26
```

The two functions update progress statistics when a task is created or its completion status changes. We tested these using the Firebase Emulator. Task deletion does not currently trigger a statistics update.

## Security and Privacy

We used Firebase Authentication and Firestore security rules to make sure students can only access their own data. The rules also validate task durations, importance, course information, study plans and feedback. Users cannot change their role to admin or directly modify server-generated statistics.

The app currently supports the student role only. Individual nested study blocks are validated in the application but are not fully validated by Firestore rules. Study recommendations are suggestions and depend on the accuracy of the information entered by the student. We use synthetic data for evaluation and avoid sharing private records or credentials.

## Firebase Services and Current Limitations

| Service | Current status |
| --- | --- |
| Authentication | Email/password workflow used; Google Sign-In implemented but runtime verification not confirmed |
| Firestore | Integrated with deployed rules and indexes |
| Cloud Storage | Not implemented because the project is on the Spark plan and Storage requires a billing upgrade |
| Cloud Messaging | Notification permissions, topics and navigation implemented; actual push delivery not verified |
| Cloud Functions | Two triggers tested locally; not deployed to production |
| Remote Config | Adaptive scheduling toggle implemented and tested |
| Analytics | Custom events added and stream connectivity observed; individual events and funnel not verified |
| Crashlytics | Test crash received; symbolication not confirmed |

## Android APK

To build the release APK:

```bash
flutter build apk --release
```

The APK is generated at `build/app/outputs/flutter-apk/app-release.apk`.

Most of our development and app testing was done using the iOS simulator. Android runtime testing has not been completed. The APK can be installed on an Android device or emulator using:

```bash
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

The release APK will be available through the repository's Releases section once uploaded.

## Project Structure

```text
lib/
  main.dart
  models/
  repositories/
  services/
  screens/
functions/
security-tests/
test/
evaluation/
firestore.rules
firestore.indexes.json
firebase.json
```

## Project Links

- [GitHub Repository](https://github.com/greena-19/smart-study-planner)
- [GitHub Releases](https://github.com/greena-19/smart-study-planner/releases)
- Presentation and demo video links will be added before submission.

## What We Learned

Through this project, we gained experience connecting Flutter with Firebase, managing real-time data, writing security rules and testing scheduling algorithms. We also learned how to divide development work between team members and integrate frontend and backend changes using GitHub branches.

This project was developed for the Mobile Application Development course, Fall 2026. Development assistance and AI usage are documented separately in `AI_Usage_Log.md` once that file is added.
