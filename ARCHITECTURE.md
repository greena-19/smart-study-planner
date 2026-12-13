# Smart Study Planner – Architecture and Security

## 1. Architecture Overview

We developed Smart Study Planner using Flutter and Firebase. We separated the user interface, data models, repositories and services so that the scheduling logic and database operations can be maintained and tested separately.

```mermaid
flowchart TD
    UI[Flutter screens] --> State[PlannerData and application state]
    UI --> Auth[Firebase Authentication]
    State --> Repo[Firestore repositories]
    Repo --> DB[Cloud Firestore]
    State --> AI[Baseline and adaptive schedulers]
    DB --> Feedback[Study feedback]
    Feedback --> AI
    DB --> Functions[Cloud Functions - emulator tested]
    Functions --> Stats[Study progress statistics]
    RC[Remote Config] --> AI
    UI --> Monitoring[Analytics and Crashlytics]
    UI --> FCM[Firebase Messaging]
```

## 2. Main Components

- Flutter screens: login, signup, dashboard, tasks, planner and profile.
- Authentication service: email/password authentication, Google sign-in, password reset and logout.
- Repositories: handle Firestore operations for courses, tasks, study plans and feedback.
- Scheduling services: generate baseline and adaptive study plans independently of the UI.
- Effort estimator: uses accepted feedback to adjust future study duration estimates by course.
- Monitoring and notification services: integrate Remote Config, Analytics, Crashlytics and Firebase Messaging.

## 3. Firestore Data Model

All student records are stored under the authenticated user's UID.

| Collection or document | Main fields |
|---|---|
| `users/{uid}` | uid, displayName, email, role, notificationEnabled, preferences, createdAt, updatedAt |
| `users/{uid}/courses/{courseId}` | name, color, term |
| `users/{uid}/tasks/{taskId}` | title, courseId, dueAt, estimatedMinutes, difficulty, importance, status, createdAt |
| `users/{uid}/studyPlans/{planId}` | date, availableMinutes, taskIds, scheduledBlocks, generatedAt, method |
| `users/{uid}/feedback/{taskId}` | taskId, courseId, recommendationAccepted, estimatedMinutes, actualMinutes, createdAt |
| `users/{uid}/statistics/progress` | totalTasks, completedTasks, pendingTasks, completionPercentage, updatedAt |

We use Firestore snapshot listeners to keep task and course information updated. Composite indexes support filtering tasks by status or course and study plans by scheduling method.

## 4. Study Scheduling

The baseline scheduler ranks pending tasks using deadline urgency, importance and difficulty. It allocates study time until the available time is used up or there are no more eligible tasks.

The adaptive scheduler also considers whether a task fits within the remaining time and adjusts estimated durations using previous accepted feedback. Course-level adjustment factors are limited to 0.5–2.0 to avoid extreme estimates. The planner recalculates recommendations when relevant task information or available study time changes.

Both methods avoid duplicate task blocks and keep allocated minutes within the study budget. Partial study blocks are allowed. Remote Config can disable adaptive scheduling and switch the application to the baseline. The adaptive scheduler also uses the baseline if its generated schedule fails feasibility checks.

This is an explainable, rule-based recommendation system, not a trained machine-learning model or an external generative AI API.

## 5. Security and Privacy

We use Firebase Authentication to identify users and Firestore Security Rules to restrict access to their own records. The rules validate important fields such as task duration, importance, status and timestamps. Users cannot change their role to admin or directly modify server-generated statistics. Unspecified document access is denied.

Feedback must refer to an existing task and match its course and estimated duration. Study plan rules check the allowed method, time budget range, matching list lengths and unique task IDs. Individual nested block contents and total allocated minutes are validated in application code rather than fully enforced by Firestore rules.

The application currently supports a student role only; separate administrator permissions are not implemented. We use synthetic data for evaluation and avoid sending private study records to external AI services. Service account keys should never be committed to GitHub.

## 6. Cloud Functions and Reliability

Two Firestore-triggered functions recalculate progress statistics when a task is created or its completion status changes. Recalculating totals rather than incrementing counters helps avoid double counting when an event is delivered more than once. A transaction is used to update the statistics.

The functions were tested using the Firebase Emulator Suite, not deployed to production. Task deletion does not currently trigger a statistics refresh, and scanning all tasks on each relevant event may become expensive for large accounts.

Firestore listeners provide live updates, and the app includes error handling for database and authentication operations. Full offline recovery and concurrent editing behavior have not been comprehensively verified.

## 7. Testing and Evaluation

The project includes scheduler unit tests, personalization tests, comparative evaluation tests and Firestore security tests. The security test suite covers authorized access, cross-user isolation, invalid inputs, role escalation and protection of statistics.

The fixed evaluation uses 12 synthetic scenarios. Baseline average deadline-weighted completion was 54.17%, while adaptive scheduling achieved 62.50%. Both produced feasible schedules in all 12 scenarios. The improvement came from one personalized-effort scenario; these results do not establish that adaptive scheduling is better for every workload or real student.

## 8. Current Limitations

- Firebase Storage was not implemented because enabling it required a billing upgrade for our project.
- Cloud Functions were tested locally rather than deployed.
- Firebase Messaging is integrated, but end-to-end push delivery has not been verified.
- Analytics custom events are implemented, but the custom-event funnel has not been verified in the console.
- Crashlytics received a test crash; symbolication has not been confirmed.
- Development and app runtime testing were primarily on the iOS simulator. Android APK installation and runtime testing have not been confirmed.

These are areas for future testing and improvement.
