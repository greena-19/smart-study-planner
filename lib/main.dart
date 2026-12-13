import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';

import 'services/notification_service.dart';

import 'package:flutter/foundation.dart';

import 'services/firebase_monitoring_service.dart';
import 'models/study_task.dart';
import 'models/course.dart';
import 'repositories/course_repository.dart';
import 'repositories/task_repository.dart';

import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'services/auth_service.dart';
import 'services/user_service.dart';
import 'services/study_scheduler.dart';
import 'services/adaptive_scheduler.dart';
import 'models/study_plan.dart';
import 'models/study_feedback.dart';
import 'repositories/feedback_repository.dart';
import 'services/effort_estimator.dart';
import 'repositories/study_plan_repository.dart';

import 'package:google_sign_in/google_sign_in.dart';

import 'firebase_options.dart';

Future<void> monitor(Future<void> Function() action) async {
  if (Firebase.apps.isEmpty) return;
  try {
    await action();
  } catch (_) {
    debugPrint('Monitoring operation unavailable.');
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  await monitor(FirebaseMonitoringService.instance.initialize);
  runApp(const SmartStudyPlannerApp());
}

const purple = Color(0xFF7561C9);
const lavender = Color(0xFFF4F1FF);

class StudyTask {
  StudyTask({
    required this.title,
    required this.course,
    required this.due,
    required this.minutes,
    required this.difficulty,
    required this.importance,
    this.done = false,
    this.id = '',
  });

  final String id;
  String title, course, difficulty;
  DateTime due;
  int minutes, importance;
  bool done;
}

class PlannerData extends ChangeNotifier {
  PlannerData({this.uid}) {
    if (uid != null) {
      _repository = TaskRepository();
      _feedbackRepository = FeedbackRepository();
      feedbackLoading = true;
      _feedbackSubscription = _feedbackRepository!
          .watchFeedback(uid!)
          .listen(
            (records) {
              if (_disposed) return;
              feedback = records;
              feedbackLoading = false;
              feedbackError = null;
              notifyListeners();
            },
            onError: (Object e) {
              if (_disposed) return;
              feedback = [];
              feedbackLoading = false;
              feedbackError = 'Feedback unavailable. Using original estimates.';
              notifyListeners();
            },
          );
      _courseRepository = CourseRepository();
      _courseSubscription = _courseRepository!
          .watchCourses(uid!)
          .listen(
            (records) {
              courses
                ..clear()
                ..addAll(records);
              coursesLoading = false;
              courseError = null;
              if (!_disposed) notifyListeners();
            },
            onError: (Object e) {
              coursesLoading = false;
              courseError = 'Unable to load courses.';
              debugPrint('Course stream error: $e');
              if (!_disposed) notifyListeners();
            },
          );
      loading = true;
      _subscription = _repository!
          .watchTasks(uid!)
          .listen(
            (records) {
              tasks
                ..clear()
                ..addAll(
                  records.map(
                    (r) => StudyTask(
                      id: r.id,
                      title: r.title,
                      course: r.courseId,
                      due: r.dueAt,
                      minutes: r.estimatedMinutes,
                      difficulty: r.difficulty,
                      importance: r.importance,
                      done: r.isCompleted,
                    ),
                  ),
                );
              loading = false;
              error = null;
              if (!_disposed) notifyListeners();
            },
            onError: (Object e, StackTrace stackTrace) {
              debugPrint('Firestore task stream error: $e');
              debugPrintStack(stackTrace: stackTrace);
              loading = false;
              error = 'Unable to load tasks. Check your connection and sign in again.';
              if (!_disposed) notifyListeners();
            },
          );
    }
  }
  final String? uid;
  FeedbackRepository? _feedbackRepository;
  StreamSubscription<List<StudyFeedback>>? _feedbackSubscription;
  List<StudyFeedback> feedback = [];
  bool feedbackLoading = false;
  String? feedbackError;
  Map<String, double> get effortFactors =>
      EffortEstimator().calculateFactors(feedback);

  Future<void> recordFeedback(StudyTask task, int actual, bool accepted) async {
    final repository = _feedbackRepository;
    if (repository == null || uid == null || task.id.isEmpty) {
      throw StateError('A saved task and signed-in user are required.');
    }
    await repository.addFeedback(
      uid!,
      StudyFeedback(
        id: task.id,
        taskId: task.id,
        courseId: task.course,
        recommendationAccepted: accepted,
        estimatedMinutes: task.minutes,
        actualMinutes: actual,
      ),
    );
    unawaited(
      monitor(
        () => FirebaseMonitoringService.instance.logFeedbackSubmitted(
          accepted: accepted,
        ),
      ),
    );
  }

  TaskRepository? _repository;
  CourseRepository? _courseRepository;
  StreamSubscription<List<Course>>? _courseSubscription;
  final List<Course> courses = [];
  bool coursesLoading = true;
  String? courseError;

  String courseName(String id) {
    for (final course in courses) {
      if (course.id == id) return course.name;
    }
    return id;
  }

  Future<String> createCourse(String name, String term) async {
    final repository = _courseRepository;
    if (repository == null || uid == null) {
      throw StateError('Sign in first.');
    }
    final course = Course(id: '', name: name, color: '#7561C9', term: term);
    final id = await repository.addCourse(uid!, course);
    return id;
  }

  StreamSubscription<List<StudyTaskRecord>>? _subscription;
  final List<StudyTask> tasks = [];
  bool loading = false;
  bool _disposed = false;
  String? error;
  int get completed => tasks.where((t) => t.done).length;
  int get pending => tasks.where((t) => !t.done).length;

  StudyTaskRecord _record(StudyTask t) => StudyTaskRecord(
    id: t.id,
    title: t.title,
    courseId: t.course,
    dueAt: t.due,
    estimatedMinutes: t.minutes,
    difficulty: t.difficulty,
    importance: t.importance,
    status: t.done ? 'completed' : 'pending',
  );
  Future<void> _write(Future<void> Function() action) async {
    try {
      error = null;
      await action();
      debugPrint('Firestore: Task operation successful');
    } on FirebaseException catch (e, stackTrace) {
      debugPrint('Firestore error code: ${e.code}');
      debugPrint('Firestore error message: ${e.message}');
      debugPrintStack(stackTrace: stackTrace);
      error = 'Firestore error: ${e.code}';
    } catch (e, stackTrace) {
      debugPrint('Task operation failed: $e');
      debugPrintStack(stackTrace: stackTrace);
      error = 'Unable to save task. Please try again.';
    } finally {
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> add(StudyTask task) => _write(() async {
    await _repository!.addTask(uid!, _record(task));
    unawaited(monitor(FirebaseMonitoringService.instance.logTaskCreated));
  });
  Future<void> toggle(StudyTask task) => _write(() async {
    await _repository!.setCompleted(uid!, task.id, !task.done);
  });
  Future<void> remove(StudyTask task) => _write(() async {
    await _repository!.deleteTask(uid!, task.id);
  });
  Future<void> update(StudyTask task) => _write(() async {
    await _repository!.updateTask(uid!, _record(task));
  });
  @override
  void dispose() {
    _disposed = true;
    _subscription?.cancel();
    _courseSubscription?.cancel();
    _feedbackSubscription?.cancel();
    super.dispose();
  }
}

class SmartStudyPlannerApp extends StatefulWidget {
  const SmartStudyPlannerApp({super.key});

  @override
  State<SmartStudyPlannerApp> createState() => _SmartStudyPlannerAppState();
}

class _SmartStudyPlannerAppState extends State<SmartStudyPlannerApp> {
  late final Stream<User?>? session = Firebase.apps.isEmpty
      ? null
      : AuthService().authStateChanges;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Smart Study Planner',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: purple),
        scaffoldBackgroundColor: const Color(0xFFFAF9FF),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFFFAF9FF),
          foregroundColor: Color(0xFF28233D),
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
      ),
      home: session == null
          ? LoginPage(data: PlannerData())
          : StreamBuilder<User?>(
              stream: session,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Scaffold(
                    body: Center(
                      child: Text(
                        'Unable to restore session. Restart the app.',
                      ),
                    ),
                  );
                }
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Scaffold(
                    body: Center(child: CircularProgressIndicator()),
                  );
                }
                final user = snapshot.data;
                if (user == null) return LoginPage(data: PlannerData());
                return _SignedInSession(key: ValueKey(user.uid), user: user);
              },
            ),
    );
  }
}

class _SignedInSession extends StatefulWidget {
  const _SignedInSession({super.key, required this.user});
  final User user;

  @override
  State<_SignedInSession> createState() => _SignedInSessionState();
}

class _SignedInSessionState extends State<_SignedInSession> {
  late final data = PlannerData(uid: widget.user.uid);

  @override
  void dispose() {
    data.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      AppShell(data: data, email: widget.user.email ?? '');
}

class LoginPage extends StatefulWidget {
  final PlannerData data;

  const LoginPage({super.key, required this.data});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final email = TextEditingController();
  final password = TextEditingController();

  bool loading = false;

  Future<void> login() async {
    if (loading) return;
    if (email.text.trim().isEmpty || password.text.isEmpty) {
      showError('Enter your email and password.');
      return;
    }
    setState(() => loading = true);
    try {
      await AuthService().signIn(email: email.text, password: password.text);
    } on FirebaseAuthException catch (e) {
      if (mounted) showError(AuthService.errorMessage(e));
    } catch (_) {
      if (mounted) showError('Sign in failed. Please try again.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> loginWithGoogle() async {
    if (loading) return;
    setState(() => loading = true);
    try {
      await AuthService().signInWithGoogle();
    } on GoogleSignInException catch (e) {
      if (mounted && e.code != GoogleSignInExceptionCode.canceled) {
        showError('Google sign-in failed (${e.code.name}). Please try again.');
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) showError(AuthService.errorMessage(e));
    } catch (_) {
      if (mounted) showError('Google sign-in failed. Please try again.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> resetPassword() async {
    if (loading) return;
    final address = email.text.trim();
    if (address.isEmpty || !address.contains('@')) {
      showError('Enter a valid email address first.');
      return;
    }
    setState(() => loading = true);
    const confirmation =
        'If an account exists for this email, a password reset link will be sent.';
    try {
      await AuthService().resetPassword(address);
      if (mounted) showError(confirmation);
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        showError(
          e.code == 'user-not-found'
              ? confirmation
              : AuthService.errorMessage(e),
        );
      }
    } catch (_) {
      if (mounted) showError('Unable to request a reset. Please try again.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void showError(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(26),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 430),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.auto_awesome, color: purple, size: 64),
                const SizedBox(height: 14),
                const Text(
                  'Smart Study Planner',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Plan smarter. Study better.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.black54),
                ),
                const SizedBox(height: 34),
                TextField(
                  controller: email,
                  enabled: !loading,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Email',
                    prefixIcon: Icon(Icons.email_outlined),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: password,
                  enabled: !loading,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Password',
                    prefixIcon: Icon(Icons.lock_outline),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 22),
                FilledButton(
                  onPressed: loading ? null : login,
                  child: Padding(
                    padding: const EdgeInsets.all(13),
                    child: loading
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Sign In'),
                  ),
                ),
                TextButton(
                  onPressed: loading
                      ? null
                      : () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const SignupPage(),
                            ),
                          );
                        },
                  child: const Text('Create an account'),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: loading ? null : loginWithGoogle,
                  icon: const Icon(Icons.account_circle_outlined),
                  label: const Text('Sign in with Google'),
                ),
                TextButton(
                  onPressed: loading ? null : resetPassword,
                  child: const Text('Forgot Password?'),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Sign in with your registered account.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: Colors.black45),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class SignupPage extends StatefulWidget {
  const SignupPage({super.key});

  @override
  State<SignupPage> createState() => _SignupPageState();
}

class _SignupPageState extends State<SignupPage> {
  final name = TextEditingController();
  final email = TextEditingController();
  final password = TextEditingController();
  final auth = AuthService();
  bool loading = false;

  Future<void> register() async {
    if (loading) return;
    if (name.text.trim().isEmpty ||
        !email.text.contains('@') ||
        password.text.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please complete all fields correctly.')),
      );
      return;
    }
    setState(() => loading = true);
    try {
      await auth.signUp(
        name: name.text,
        email: email.text,
        password: password.text,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Account created successfully.')),
      );
      Navigator.pop(context);
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(AuthService.errorMessage(e))));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Registration failed. Please try again.')),
      );
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  void dispose() {
    name.dispose();
    email.dispose();
    password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create Account')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          TextField(
            controller: name,
            decoration: const InputDecoration(
              labelText: 'Full name',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: email,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: 'Email',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: password,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Password',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 22),
          FilledButton(
            onPressed: loading ? null : register,
            child: loading
                ? const SizedBox(
                    height: 22,
                    width: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Create Account'),
          ),
        ],
      ),
    );
  }
}

class AppShell extends StatefulWidget {
  final PlannerData data;
  final String email;

  const AppShell({super.key, required this.data, required this.email});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int index = 0;
  StreamSubscription<RemoteMessage>? _foreground;
  StreamSubscription<RemoteMessage>? _opened;
  StreamSubscription<dynamic>? _preferences;
  bool _remindersEnabled = false;
  Future<void> _syncQueue = Future.value();

  @override
  void initState() {
    super.initState();
    final uid = widget.data.uid;
    if (uid == null || Firebase.apps.isEmpty) return;
    final service = NotificationService.instance;
    _foreground = service.foregroundMessages.listen((message) {
      if (!mounted || !_remindersEnabled) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Study reminder: review your study plan.'),
          action: SnackBarAction(
            label: 'Open',
            onPressed: () => _openReminder(message),
          ),
        ),
      );
    });
    _opened = service.openedMessages.listen(_openReminder);
    _preferences = UserService()
        .watchProfile(uid)
        .listen(
          (snapshot) {
            final data = snapshot.data();
            final prefs = data?['preferences'];
            final enabled =
                data?['notificationEnabled'] == true &&
                prefs is Map &&
                prefs['studyReminders'] == true;
            _remindersEnabled = enabled;
            _syncQueue = _syncQueue.then((_) async {
              if (!mounted || FirebaseAuth.instance.currentUser?.uid != uid) {
                return;
              }
              if (_remindersEnabled) {
                if (await service.initialize() &&
                    mounted &&
                    _remindersEnabled) {
                  await service.subscribeToReminders();
                }
              } else {
                await service.unsubscribeFromReminders();
              }
            });
          },
          onError: (Object error) {
            _remindersEnabled = false;
            debugPrint('Notification preferences unavailable.');
          },
        );
    unawaited(_checkInitialMessage());
  }

  Future<void> _checkInitialMessage() async {
    try {
      final message = await NotificationService.instance.getInitialMessage();
      if (message != null) _openReminder(message);
    } catch (_) {
      debugPrint('Initial notification unavailable.');
    }
  }

  void _openReminder(RemoteMessage message) {
    if (!mounted) return;
    final route = message.data['route'];
    if (route == 'planner' || route == null) {
      setState(() => index = 2);
    }
  }

  @override
  void dispose() {
    _foreground?.cancel();
    _opened?.cancel();
    _preferences?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      DashboardPage(data: widget.data, go: (i) => setState(() => index = i)),
      TasksPage(data: widget.data),
      PlannerPage(data: widget.data),
      RecommendationsPage(data: widget.data),
      ProfilePage(email: widget.email),
    ];

    return AnimatedBuilder(
      animation: widget.data,
      builder: (_, _) => Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              if (widget.data.loading) const LinearProgressIndicator(),
              if (widget.data.error != null)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    widget.data.error!,
                    style: const TextStyle(color: Colors.red),
                  ),
                ),
              Expanded(child: pages[index]),
            ],
          ),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: index,
          onDestinationSelected: (i) {
            setState(() => index = i);
          },
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home),
              label: 'Home',
            ),
            NavigationDestination(icon: Icon(Icons.checklist), label: 'Tasks'),
            NavigationDestination(
              icon: Icon(Icons.calendar_month_outlined),
              label: 'Planner',
            ),
            NavigationDestination(
              icon: Icon(Icons.auto_awesome_outlined),
              label: 'AI Plan',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline),
              label: 'Profile',
            ),
          ],
        ),
      ),
    );
  }
}

class PageTitle extends StatelessWidget {
  final String title, subtitle;

  const PageTitle(this.title, this.subtitle, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 27, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(subtitle, style: const TextStyle(color: Colors.black54)),
        ],
      ),
    );
  }
}

class DashboardPage extends StatelessWidget {
  final PlannerData data;
  final void Function(int) go;

  const DashboardPage({super.key, required this.data, required this.go});

  @override
  Widget build(BuildContext context) {
    final pending = data.tasks.where((t) => !t.done).toList()
      ..sort((a, b) => a.due.compareTo(b.due));

    final total = data.tasks.length;
    final pct = total == 0 ? 0.0 : data.completed / total;

    return ListView(
      padding: const EdgeInsets.only(bottom: 20),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
          child: Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Hello, Student!',
                      style: TextStyle(
                        fontSize: 27,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'Let’s make today productive.',
                      style: TextStyle(color: Colors.black54),
                    ),
                  ],
                ),
              ),
              const CircleAvatar(
                backgroundColor: lavender,
                child: Icon(Icons.school, color: purple),
              ),
            ],
          ),
        ),
        Card(
          margin: const EdgeInsets.all(16),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Your progress',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                LinearProgressIndicator(
                  value: pct,
                  minHeight: 9,
                  borderRadius: BorderRadius.circular(8),
                  color: purple,
                  backgroundColor: lavender,
                ),
                const SizedBox(height: 8),
                Text('${data.completed} of $total tasks completed'),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              _stat('Pending', '${data.pending}', Icons.pending_actions),
              _stat('Completed', '${data.completed}', Icons.task_alt),
              _stat('Total', '${data.tasks.length}', Icons.library_books),
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, 8),
          child: Text(
            'Quick actions',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                child: _action(
                  context,
                  'Add task',
                  Icons.add_task,
                  () => showTaskDialog(context, data),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _action(
                  context,
                  'Generate plan',
                  Icons.auto_awesome,
                  () => go(3),
                ),
              ),
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, 8),
          child: Text(
            'Upcoming tasks',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ),
        if (pending.isEmpty)
          const Padding(
            padding: EdgeInsets.all(20),
            child: Text('You are all caught up!'),
          )
        else
          ...pending
              .take(4)
              .map(
                (t) => ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: lavender,
                    child: Icon(Icons.book, color: purple),
                  ),
                  title: Text(t.title),
                  subtitle: Text(
                    '${data.courseName(t.course)} • ${dueLabel(t.due)}',
                  ),
                  trailing: Text('${t.minutes} min'),
                ),
              ),
      ],
    );
  }

  Widget _stat(String label, String value, IconData icon) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          child: Column(
            children: [
              Icon(icon, color: purple),
              const SizedBox(height: 5),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                label,
                style: const TextStyle(fontSize: 12, color: Colors.black54),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _action(BuildContext c, String text, IconData icon, VoidCallback tap) {
    return FilledButton.tonal(
      onPressed: tap,
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 16),
      ),
      child: Column(
        children: [Icon(icon), const SizedBox(height: 5), Text(text)],
      ),
    );
  }
}

class TasksPage extends StatefulWidget {
  final PlannerData data;

  const TasksPage({super.key, required this.data});

  @override
  State<TasksPage> createState() => _TasksPageState();
}

class _TasksPageState extends State<TasksPage> {
  PlannerData get data => widget.data;
  String filter = 'all';
  Stream<List<StudyTaskRecord>>? filtered;

  void selectFilter(String value) {
    final uid = data.uid;
    final repo = data._repository;
    setState(() {
      filter = value;
      filtered = uid == null || repo == null || value == 'all'
          ? null
          : value.startsWith('course:')
          ? repo.watchTasksByCourse(uid, value.substring(7))
          : repo.watchTasksByStatus(uid, value);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const PageTitle('My Tasks', 'Create and track your assignments.'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => showTaskDialog(context, data),
              icon: const Icon(Icons.add),
              label: const Text('Add Task'),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: OutlinedButton.icon(
            onPressed: () => showCourseDialog(context, data),
            icon: const Icon(Icons.school_outlined),
            label: const Text('Add Course'),
          ),
        ),
        if (data.coursesLoading) const LinearProgressIndicator(),
        if (data.courseError != null) Text(data.courseError!),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: DropdownButton<String>(
            isExpanded: true,
            value: filter,
            items: [
              const DropdownMenuItem(value: 'all', child: Text('All tasks')),
              const DropdownMenuItem(value: 'pending', child: Text('Pending')),
              const DropdownMenuItem(
                value: 'completed',
                child: Text('Completed'),
              ),
              ...data.courses.map(
                (c) => DropdownMenuItem(
                  value: 'course:${c.id}',
                  child: Text('Course: ${c.name}'),
                ),
              ),
            ],
            onChanged: (v) => selectFilter(v ?? 'all'),
          ),
        ),
        Expanded(
          child: filtered == null
              ? taskList(data.tasks)
              : StreamBuilder<List<StudyTaskRecord>>(
                  key: ValueKey(filter),
                  stream: filtered,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return const Center(
                        child: Text('Unable to load filtered tasks.'),
                      );
                    }
                    if (!snapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    return taskList(
                      snapshot.data!
                          .map(
                            (r) => StudyTask(
                              id: r.id,
                              title: r.title,
                              course: r.courseId,
                              due: r.dueAt,
                              minutes: r.estimatedMinutes,
                              difficulty: r.difficulty,
                              importance: r.importance,
                              done: r.isCompleted,
                            ),
                          )
                          .toList(),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget taskList(List<StudyTask> tasks) => tasks.isEmpty
      ? const Center(child: Text('No matching tasks.'))
      : ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: tasks.length,
          itemBuilder: (context, i) {
            final t = tasks[i];

            return Card(
              child: CheckboxListTile(
                value: t.done,
                onChanged: (_) => data.toggle(t),
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(
                  t.title,
                  style: TextStyle(
                    decoration: t.done ? TextDecoration.lineThrough : null,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  '${data.courseName(t.course)} • ${dueLabel(t.due)}\n'
                  '${t.minutes} min • ${t.difficulty} • '
                  'Importance ${t.importance}/3',
                ),
                isThreeLine: true,
                secondary: PopupMenuButton<String>(
                  onSelected: (v) {
                    if (v == 'delete') {
                      data.remove(t);
                    }
                    if (v == 'feedback') {
                      showFeedbackDialog(context, data, t);
                    }
                    if (v == 'edit') {
                      showTaskDialog(context, data, task: t);
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'feedback',
                      child: Text('Record Feedback'),
                    ),
                    PopupMenuItem(value: 'edit', child: Text('Edit')),
                    PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
              ),
            );
          },
        );
}

Future<void> showCourseDialog(BuildContext context, PlannerData data) async {
  await showDialog<void>(
    context: context,
    builder: (_) => _CourseDialog(data: data),
  );
}

class _CourseDialog extends StatefulWidget {
  const _CourseDialog({required this.data});
  final PlannerData data;
  @override
  State<_CourseDialog> createState() => _CourseDialogState();
}

class _CourseDialogState extends State<_CourseDialog> {
  final name = TextEditingController();
  final term = TextEditingController();
  bool saving = false;
  String? error;
  @override
  void dispose() {
    name.dispose();
    term.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (name.text.trim().isEmpty || term.text.trim().isEmpty) {
      setState(() => error = 'Enter a course name and academic term.');
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.data.createCourse(name.text.trim(), term.text.trim());
      if (mounted) Navigator.pop(context);
    } catch (e) {
      debugPrint('Course save error: $e');
      if (mounted) {
        setState(() {
          saving = false;
          error = 'Unable to save course. Try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Add Course'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: name,
          maxLength: 200,
          enabled: !saving,
          decoration: const InputDecoration(labelText: 'Course name'),
        ),
        TextField(
          controller: term,
          maxLength: 100,
          enabled: !saving,
          decoration: const InputDecoration(labelText: 'Academic term'),
        ),
        if (error != null)
          Text(error!, style: const TextStyle(color: Colors.red)),
      ],
    ),
    actions: [
      TextButton(
        onPressed: saving ? null : () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: saving ? null : save,
        child: Text(saving ? 'Saving...' : 'Save'),
      ),
    ],
  );
}

Future<void> showTaskDialog(
  BuildContext context,
  PlannerData data, {
  StudyTask? task,
}) async {
  await showDialog<void>(
    context: context,
    builder: (_) => _TaskDialog(data: data, task: task),
  );
}

class _TaskDialog extends StatefulWidget {
  const _TaskDialog({required this.data, this.task});
  final PlannerData data;
  final StudyTask? task;
  @override
  State<_TaskDialog> createState() => _TaskDialogState();
}

class _TaskDialogState extends State<_TaskDialog> {
  late final title = TextEditingController(text: widget.task?.title ?? '');
  late final minutes = TextEditingController(
    text: '${widget.task?.minutes ?? 60}',
  );
  late String? courseId = widget.task?.course;
  late DateTime due =
      widget.task?.due ?? DateTime.now().add(const Duration(days: 1));
  late String difficulty = widget.task?.difficulty ?? 'Medium';
  late int importance = widget.task?.importance ?? 2;
  String? error;
  @override
  void dispose() {
    title.dispose();
    minutes.dispose();
    super.dispose();
  }

  void save() {
    final m = int.tryParse(minutes.text);
    if (title.text.trim().isEmpty ||
        title.text.trim().length > 200 ||
        courseId == null ||
        m == null ||
        m < 1 ||
        m > 1440) {
      setState(
        () => error =
            'Enter a title, select a course and valid minutes (1–1440).',
      );
      return;
    }
    final task = widget.task;
    final updated = StudyTask(
      id: task?.id ?? '',
      title: title.text.trim(),
      course: courseId!,
      due: due,
      minutes: m,
      difficulty: difficulty,
      importance: importance,
      done: task?.done ?? false,
    );
    if (task == null) {
      widget.data.add(updated);
    } else {
      widget.data.update(updated);
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.data,
    builder: (context, _) {
      final courses = widget.data.courses;
      final legacy = courseId != null && !courses.any((c) => c.id == courseId);
      return AlertDialog(
        title: Text(widget.task == null ? 'Add Task' : 'Edit Task'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: title,
                decoration: const InputDecoration(labelText: 'Task title'),
              ),
              DropdownButtonFormField<String>(
                initialValue: courseId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Course'),
                items: [
                  if (legacy)
                    DropdownMenuItem(
                      value: courseId,
                      child: Text(
                        widget.data.courseName(courseId!),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ...courses.map(
                    (c) => DropdownMenuItem(
                      value: c.id,
                      child: Text(c.name, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                ],
                onChanged: (v) => setState(() => courseId = v),
              ),
              TextButton.icon(
                onPressed: () => showCourseDialog(context, widget.data),
                icon: const Icon(Icons.add),
                label: const Text('Create course'),
              ),
              if (widget.data.coursesLoading) const LinearProgressIndicator(),
              if (widget.data.courseError != null)
                Text(widget.data.courseError!),
              TextField(
                controller: minutes,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Estimated minutes',
                ),
              ),
              DropdownButtonFormField<String>(
                initialValue: difficulty,
                decoration: const InputDecoration(labelText: 'Difficulty'),
                items: ['Easy', 'Medium', 'Hard']
                    .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                    .toList(),
                onChanged: (v) => setState(() => difficulty = v ?? 'Medium'),
              ),
              DropdownButtonFormField<int>(
                initialValue: importance,
                decoration: const InputDecoration(labelText: 'Importance'),
                items: [1, 2, 3, if (importance > 3) importance]
                    .map((v) => DropdownMenuItem(value: v, child: Text('$v')))
                    .toList(),
                onChanged: (v) => setState(() => importance = v ?? 2),
              ),
              TextButton.icon(
                onPressed: () async {
                  final now = DateTime.now();
                  final first = now.subtract(const Duration(days: 365));
                  final last = now.add(const Duration(days: 730));
                  final d = await showDatePicker(
                    context: context,
                    initialDate: due.isBefore(first)
                        ? first
                        : due.isAfter(last)
                        ? last
                        : due,
                    firstDate: first,
                    lastDate: last,
                  );
                  if (mounted && d != null) setState(() => due = d);
                },
                icon: const Icon(Icons.calendar_today),
                label: Text('Due: ${dueLabel(due)}'),
              ),
              if (error != null)
                Text(error!, style: const TextStyle(color: Colors.red)),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(onPressed: save, child: const Text('Save')),
        ],
      );
    },
  );
}

Future<void> showFeedbackDialog(
  BuildContext context,
  PlannerData data,
  StudyTask task,
) async {
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _FeedbackDialog(data: data, task: task),
  );
}

class _FeedbackDialog extends StatefulWidget {
  const _FeedbackDialog({required this.data, required this.task});
  final PlannerData data;
  final StudyTask task;

  @override
  State<_FeedbackDialog> createState() => _FeedbackDialogState();
}

class _FeedbackDialogState extends State<_FeedbackDialog> {
  final actual = TextEditingController();
  bool accepted = false;
  bool saving = false;
  String? error;

  @override
  void initState() {
    super.initState();
    for (final item in widget.data.feedback) {
      if (item.taskId == widget.task.id) {
        actual.text = '${item.actualMinutes}';
        accepted = item.recommendationAccepted;
        break;
      }
    }
  }

  @override
  void dispose() {
    actual.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (saving) return;
    final minutes = int.tryParse(actual.text.trim());
    if (minutes == null || minutes < 1 || minutes > 1440) {
      setState(() => error = 'Enter actual minutes between 1 and 1440.');
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.data.recordFeedback(widget.task, minutes, accepted);
      if (!mounted) return;
      Navigator.pop(context);
    } catch (e) {
      debugPrint('Feedback save failed: $e');
      if (mounted) {
        setState(() {
          saving = false;
          error = 'Unable to save feedback. Check your connection and task details.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: AlertDialog(
      title: const Text('Record Feedback'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.task.title),
            Text('Original estimate: ${widget.task.minutes} min'),
            TextField(
              controller: actual,
              enabled: !saving,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Actual total study minutes',
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Followed the recommendation'),
              value: accepted,
              onChanged: saving
                  ? null
                  : (value) => setState(() => accepted = value),
            ),
            const Text(
              'Enter the total time for the entire task. Saving again replaces its previous feedback.',
            ),
            if (error != null)
              Text(error!, style: const TextStyle(color: Colors.red)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: saving ? null : save,
          child: Text(saving ? 'Saving...' : 'Save Feedback'),
        ),
      ],
    ),
  );
}

class PlannerPage extends StatelessWidget {
  final PlannerData data;
  const PlannerPage({super.key, required this.data});
  @override
  Widget build(BuildContext context) =>
      _SchedulePage(data: data, planner: true);
}

class RecommendationsPage extends StatelessWidget {
  final PlannerData data;
  const RecommendationsPage({super.key, required this.data});
  @override
  Widget build(BuildContext context) =>
      _SchedulePage(data: data, planner: false);
}

class _SchedulePage extends StatefulWidget {
  final PlannerData data;
  final bool planner;
  const _SchedulePage({required this.data, required this.planner});
  @override
  State<_SchedulePage> createState() => _SchedulePageState();
}

class _SchedulePageState extends State<_SchedulePage> {
  int available = 180;
  DateTime selected = DateTime.now();
  bool generated = false;
  bool useBaseline = false;
  bool saving = false;
  final baseline = StudyScheduler();
  final adaptive = AdaptiveScheduler();
  late final StudyPlanRepository repository = StudyPlanRepository();
  String historyFilter = 'all';
  late Stream<List<StudyPlan>> history = repository.watchPlans(
    widget.data.uid!,
  );

  bool adaptiveEnabled = true;
  bool refreshingConfig = false;

  @override
  void initState() {
    super.initState();
    if (Firebase.apps.isNotEmpty) {
      adaptiveEnabled =
          FirebaseMonitoringService.instance.adaptiveSchedulingEnabled;
    }
  }

  Future<void> refreshConfig() async {
    setState(() => refreshingConfig = true);
    try {
      final enabled = await FirebaseMonitoringService.instance
          .refreshConfiguration();
      if (mounted) setState(() => adaptiveEnabled = enabled);
    } finally {
      if (mounted) setState(() => refreshingConfig = false);
    }
  }

  void generate({required bool baselineOnly}) {
    setState(() {
      generated = true;
      useBaseline = baselineOnly;
    });
    final result = schedule();
    unawaited(
      monitor(
        () => FirebaseMonitoringService.instance.logPlanGenerated(
          method: result.method,
          availableMinutes: result.availableMinutes,
          scheduledMinutes: result.scheduledMinutes,
        ),
      ),
    );
  }

  StudySchedule schedule() {
    final tasks = widget.data.tasks.map(widget.data._record).toList();
    if (useBaseline || !adaptiveEnabled) {
      return baseline.generateBaseline(
        tasks: tasks,
        availableMinutes: available,
        now: selected,
      );
    }
    return adaptive.reschedule(
      updatedTasks: tasks,
      remainingAvailableMinutes: available,
      effortFactors: widget.data.effortFactors,
      now: selected,
    );
  }

  Future<void> save(StudySchedule result) async {
    if (saving || widget.data.uid == null) return;
    setState(() => saving = true);
    try {
      await repository.savePlan(
        widget.data.uid!,
        StudyPlan.fromSchedule(schedule: result, date: selected),
      );
      unawaited(
        monitor(
          () => FirebaseMonitoringService.instance.logPlanSaved(
            method: result.method,
          ),
        ),
      );
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Study plan saved.')));
      }
    } catch (e, stack) {
      unawaited(
        monitor(
          () => FirebaseMonitoringService.instance.recordError(
            StateError('Study plan save failed'),
            stack,
          ),
        ),
      );
      debugPrint('Study plan save failed: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Unable to save plan. Please try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> pickDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final date = await showDatePicker(
      context: context,
      initialDate: selected,
      firstDate: today.subtract(const Duration(days: 30)),
      lastDate: today.add(const Duration(days: 90)),
    );
    if (mounted && date != null) setState(() => selected = date);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.data,
      builder: (context, _) {
        final result =
            generated && !widget.data.loading && widget.data.error == null
            ? schedule()
            : null;
        return ListView(
          padding: const EdgeInsets.only(bottom: 20),
          children: [
            PageTitle(
              widget.planner ? 'Study Planner' : 'AI Recommendations',
              widget.planner
                  ? 'Plan focused sessions around your availability.'
                  : 'Understand what to study first and why.',
            ),
            Card(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      adaptiveEnabled ? 'Adaptive scheduling enabled' : 'Adaptive scheduling disabled remotely. Using baseline.',
                    ),
                    TextButton.icon(
                      onPressed: refreshingConfig || saving
                          ? null
                          : refreshConfig,
                      icon: const Icon(Icons.refresh),
                      label: Text(
                        refreshingConfig
                            ? 'Refreshing...'
                            : 'Refresh configuration',
                      ),
                    ),
                    const Text('Available study time'),
                    DropdownButton<int>(
                      value: available,
                      isExpanded: true,
                      items: [0, 30, 60, 90, 120, 180, 240, 300]
                          .map(
                            (v) => DropdownMenuItem(
                              value: v,
                              child: Text('$v minutes'),
                            ),
                          )
                          .toList(),
                      onChanged: saving
                          ? null
                          : (v) => setState(() => available = v ?? 180),
                    ),
                    if (widget.planner)
                      TextButton.icon(
                        onPressed: saving ? null : pickDate,
                        icon: const Icon(Icons.calendar_month),
                        label: Text(
                          MaterialLocalizations.of(context)
                              .formatMediumDate(selected),
                        ),
                      ),
                    FilledButton.icon(
                      onPressed:
                          saving ||
                              widget.data.loading ||
                              widget.data.error != null
                          ? null
                          : () => generate(baselineOnly: false),
                      icon: const Icon(Icons.auto_awesome),
                      label: Text(
                        adaptiveEnabled
                            ? 'Generate Study Plan'
                            : 'Generate Baseline Plan',
                      ),
                    ),
                    OutlinedButton(
                      onPressed:
                          saving ||
                              widget.data.loading ||
                              widget.data.error != null
                          ? null
                          : () => generate(baselineOnly: true),
                      child: const Text('Use baseline'),
                    ),
                  ],
                ),
              ),
            ),
            if (widget.data.feedbackLoading) const LinearProgressIndicator(),
            if (widget.data.feedbackError != null)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(widget.data.feedbackError!),
              ),
            if (adaptiveEnabled &&
                !useBaseline &&
                widget.data.effortFactors.isNotEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Personalized effort: ${widget.data.effortFactors.entries.map((e) => "${widget.data.courseName(e.key)} ${e.value.toStringAsFixed(2)}×").join(", ")}',
                ),
              ),
            if (result == null)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text('Choose your available time and generate a plan.'),
              ),
            if (result != null) ...[
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${result.method == 'adaptive' ? 'Adaptive' : 'Baseline'} study plan',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      '${result.scheduledMinutes} / ${result.availableMinutes} minutes scheduled',
                    ),
                    Text('${result.remainingMinutes} minutes remaining'),
                    LinearProgressIndicator(
                      value: result.availableMinutes == 0
                          ? 0.0
                          : result.scheduledMinutes / result.availableMinutes,
                      color: purple,
                      backgroundColor: lavender,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Suggestions refresh when tasks or available time change. Availability is the remaining study budget; adjust it after studying.',
                    ),
                  ],
                ),
              ),
              if (result.blocks.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('No study blocks to schedule.'),
                ),
              ...result.blocks.asMap().entries.map((entry) {
                final block = entry.value;
                final task = widget.data.tasks.firstWhere(
                  (t) => t.id == block.taskId,
                );
                return Card(
                  margin: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 5,
                  ),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: lavender,
                      child: Text('${entry.key + 1}'),
                    ),
                    title: Text(block.title),
                    subtitle: Text(
                      '${widget.data.courseName(task.course)} • ${block.minutes} min\n${block.reason}',
                    ),
                    trailing: PopupMenuButton<String>(
                      enabled: !saving,
                      onSelected: (value) {
                        if (value == 'feedback') {
                          showFeedbackDialog(context, widget.data, task);
                        } else if (value == 'complete' && !task.done) {
                          widget.data.toggle(task);
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: 'feedback',
                          child: Text('Record Feedback'),
                        ),
                        PopupMenuItem(
                          value: 'complete',
                          child: Text('Mark task complete'),
                        ),
                      ],
                    ),
                  ),
                );
              }),
              Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton.icon(
                  onPressed: saving || widget.data.uid == null
                      ? null
                      : () => save(result),
                  icon: const Icon(Icons.save_outlined),
                  label: Text(saving ? 'Saving...' : 'Save Study Plan'),
                ),
              ),
            ],
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Saved study plans',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
            if (widget.data.uid != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: DropdownButton<String>(
                  isExpanded: true,
                  value: historyFilter,
                  items: const [
                    DropdownMenuItem(
                      value: 'all',
                      child: Text('All saved plans'),
                    ),
                    DropdownMenuItem(
                      value: 'baseline',
                      child: Text('Baseline'),
                    ),
                    DropdownMenuItem(
                      value: 'adaptive',
                      child: Text('Adaptive'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() {
                      historyFilter = value;
                      history = value == 'all'
                          ? repository.watchPlans(widget.data.uid!)
                          : repository.watchPlansByMethod(
                              widget.data.uid!,
                              value,
                            );
                    });
                  },
                ),
              ),
            if (widget.data.uid != null)
              StreamBuilder<List<StudyPlan>>(
                key: ValueKey(historyFilter),
                stream: history,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('Unable to load saved plans.'),
                    );
                  }
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final plans = snapshot.data!;
                  if (plans.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('No saved plans yet.'),
                    );
                  }
                  return Column(
                    children: plans
                        .map(
                          (plan) => Card(
                            margin: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 5,
                            ),
                            child: ExpansionTile(
                              title: Text(
                                '${plan.method} • ${MaterialLocalizations.of(context).formatMediumDate(plan.date)}',
                              ),
                              subtitle: Text(
                                '${plan.scheduledMinutes}/${plan.availableMinutes} min',
                              ),
                              children: plan.scheduledBlocks
                                  .map(
                                    (block) => ListTile(
                                      title: Text(block.title),
                                      subtitle: Text(block.reason),
                                      trailing: Text('${block.minutes} min'),
                                    ),
                                  )
                                  .toList(),
                            ),
                          ),
                        )
                        .toList(),
                  );
                },
              ),
          ],
        );
      },
    );
  }
}

class ProfilePage extends StatefulWidget {
  final String email;

  const ProfilePage({super.key, required this.email});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  bool notifications = true;
  bool reminders = true;
  bool signingOut = false;
  bool loadingPreferences = true;
  bool savingPreferences = false;
  bool preferencesReady = false;
  int dailyStudyMinutes = 180;
  final userService = UserService();

  @override
  void initState() {
    super.initState();
    loadPreferences();
  }

  Future<void> loadPreferences() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;
      final snapshot = await userService.userRef(user.uid).get();
      final data = snapshot.data();
      if (!mounted) return;
      if (data == null) throw StateError('User profile not found');
      final preferences = data['preferences'] as Map<String, dynamic>? ?? {};
      setState(() {
        notifications = data['notificationEnabled'] as bool? ?? true;
        reminders = preferences['studyReminders'] as bool? ?? true;
        dailyStudyMinutes = preferences['dailyStudyMinutes'] as int? ?? 180;
        preferencesReady = true;
      });
    } catch (e) {
      debugPrint('Profile loading error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to load preferences.')),
        );
      }
    } finally {
      if (mounted) setState(() => loadingPreferences = false);
    }
  }

  Future<void> savePreferences({
    bool? notificationValue,
    bool? reminderValue,
  }) async {
    if (savingPreferences || loadingPreferences || !preferencesReady) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final nextNotifications = notificationValue ?? notifications;
    final nextReminders = reminderValue ?? reminders;
    setState(() => savingPreferences = true);
    try {
      await userService.updatePreferences(
        uid: user.uid,
        notifications: nextNotifications,
        reminders: nextReminders,
        dailyStudyMinutes: dailyStudyMinutes,
      );
      if (!mounted) return;
      setState(() {
        notifications = nextNotifications;
        reminders = nextReminders;
      });
      debugPrint('Firestore: Preferences saved successfully');
    } catch (e) {
      debugPrint('Preferences error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to save preferences.')),
        );
      }
    } finally {
      if (mounted) setState(() => savingPreferences = false);
    }
  }

  Future<void> logout() async {
    if (signingOut) return;
    setState(() => signingOut = true);
    try {
      await NotificationService.instance.unsubscribeFromReminders();
      await AuthService().signOut();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sign out failed. Please try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => signingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      children: [
        const PageTitle('Profile', 'Manage your study preferences.'),
        const SizedBox(height: 10),
        const CircleAvatar(
          radius: 42,
          backgroundColor: lavender,
          child: Icon(Icons.person, color: purple, size: 46),
        ),
        const SizedBox(height: 10),
        const Center(
          child: Text(
            'Student',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
          ),
        ),
        Center(
          child: Text(
            widget.email,
            style: const TextStyle(color: Colors.black54),
          ),
        ),
        const SizedBox(height: 20),
        if (loadingPreferences || savingPreferences)
          const LinearProgressIndicator(),
        if (!loadingPreferences && !preferencesReady)
          TextButton(
            onPressed: () {
              setState(() => loadingPreferences = true);
              loadPreferences();
            },
            child: const Text('Retry loading preferences'),
          ),
        SwitchListTile(
          title: const Text('Notifications'),
          subtitle: const Text('Receive study planner notifications'),
          value: notifications,
          activeThumbColor: purple,
          onChanged:
              loadingPreferences || savingPreferences || !preferencesReady
              ? null
              : (v) => savePreferences(notificationValue: v),
        ),
        SwitchListTile(
          title: const Text('Study reminders'),
          subtitle: const Text('Remind me about upcoming tasks'),
          value: reminders,
          activeThumbColor: purple,
          onChanged:
              loadingPreferences || savingPreferences || !preferencesReady
              ? null
              : (v) => savePreferences(reminderValue: v),
        ),
        ListTile(
          leading: const Icon(
            Icons.notifications_active_outlined,
            color: purple,
          ),
          title: const Text('Check push notification setup'),
          onTap: !preferencesReady || savingPreferences
              ? null
              : () async {
                  final service = NotificationService.instance;
                  final enabled = notifications && reminders;
                  final ready =
                      enabled &&
                      await service.initialize() &&
                      await service.subscribeToReminders();
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        !enabled
                            ? 'Enable both reminder preferences first.'
                            : ready
                            ? 'Reminder topic subscribed.'
                            : 'Push unavailable. Check permission and APNs configuration.',
                      ),
                    ),
                  );
                },
        ),
        ListTile(
          leading: const Icon(Icons.logout, color: purple),
          title: Text(signingOut ? 'Signing out...' : 'Sign Out'),
          enabled: !signingOut,
          onTap: signingOut ? null : logout,
        ),
        if (kDebugMode)
          ListTile(
            leading: const Icon(Icons.bug_report_outlined, color: purple),
            title: const Text('Test Crashlytics'),
            subtitle: const Text('Debug only: intentionally closes the app.'),
            onTap: () async {
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('Trigger test crash?'),
                  content: const Text(
                    'Save your work first. The app will close intentionally.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Crash app'),
                    ),
                  ],
                ),
              );
              if (confirmed == true) {
                FirebaseMonitoringService.instance.triggerTestCrash();
              }
            },
          ),
        const ListTile(
          leading: Icon(Icons.info_outline, color: purple),
          title: Text('About Smart Study Planner'),
          subtitle: Text(
            'AI-assisted study planning with explainable recommendations.',
          ),
        ),
        const Padding(
          padding: EdgeInsets.all(18),
          child: Text(
            'Privacy note: recommendations use task details such as '
            'deadlines, importance and estimated effort.',
            style: TextStyle(color: Colors.black54, fontSize: 12),
          ),
        ),
      ],
    );
  }
}

String dueLabel(DateTime d) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final date = DateTime(d.year, d.month, d.day);
  final diff = date.difference(today).inDays;

  if (diff < 0) return 'Overdue';
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Tomorrow';

  return '${d.month}/${d.day}/${d.year}';
}
