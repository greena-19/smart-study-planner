import 'dart:async';

import 'models/study_task.dart';
import 'models/course.dart';
import 'repositories/course_repository.dart';
import 'repositories/task_repository.dart';

import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'services/auth_service.dart';
import 'services/user_service.dart';

import 'package:google_sign_in/google_sign_in.dart';

import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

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

class TasksPage extends StatelessWidget {
  final PlannerData data;

  const TasksPage({super.key, required this.data});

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
        Expanded(
          child: data.tasks.isEmpty
              ? const Center(child: Text('No tasks yet. Add your first task!'))
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: data.tasks.length,
                  itemBuilder: (context, i) {
                    final t = data.tasks[i];

                    return Card(
                      child: CheckboxListTile(
                        value: t.done,
                        onChanged: (_) => data.toggle(t),
                        controlAffinity: ListTileControlAffinity.leading,
                        title: Text(
                          t.title,
                          style: TextStyle(
                            decoration: t.done
                                ? TextDecoration.lineThrough
                                : null,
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
                            if (v == 'edit') {
                              showTaskDialog(context, data, task: t);
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'edit', child: Text('Edit')),
                            PopupMenuItem(
                              value: 'delete',
                              child: Text('Delete'),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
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

class PlannerPage extends StatefulWidget {
  final PlannerData data;

  const PlannerPage({super.key, required this.data});

  @override
  State<PlannerPage> createState() => _PlannerPageState();
}

class _PlannerPageState extends State<PlannerPage> {
  DateTime selected = DateTime.now();
  int available = 180;

  @override
  Widget build(BuildContext context) {
    final pending = widget.data.tasks.where((t) => !t.done).toList()
      ..sort((a, b) => a.due.compareTo(b.due));

    final chosen = pending.take(available ~/ 30).toList();

    return Column(
      children: [
        const PageTitle(
          'Study Planner',
          'Plan focused sessions around your availability.',
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              const Text('Study time available:'),
              const Spacer(),
              DropdownButton<int>(
                value: available,
                items: [60, 90, 120, 180, 240, 300]
                    .map(
                      (v) => DropdownMenuItem(value: v, child: Text('$v min')),
                    )
                    .toList(),
                onChanged: (v) {
                  setState(() => available = v ?? 180);
                },
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: CalendarDatePicker(
            initialDate: selected,
            firstDate: DateTime.now().subtract(const Duration(days: 30)),
            lastDate: DateTime.now().add(const Duration(days: 90)),
            onDateChanged: (d) {
              setState(() => selected = d);
            },
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 8, 20, 8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Suggested study blocks',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
          ),
        ),
        Expanded(
          child: chosen.isEmpty
              ? const Center(child: Text('No pending tasks to schedule.'))
              : ListView.builder(
                  itemCount: chosen.length,
                  itemBuilder: (c, i) {
                    final t = chosen[i];

                    return Card(
                      margin: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 5,
                      ),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: lavender,
                          child: Text('${i + 1}'),
                        ),
                        title: Text(t.title),
                        subtitle: Text(
                          '${widget.data.courseName(t.course)} • ${t.minutes} min suggested',
                        ),
                        trailing: IconButton(
                          icon: const Icon(
                            Icons.check_circle_outline,
                            color: purple,
                          ),
                          onPressed: () => widget.data.toggle(t),
                          tooltip: 'Mark complete',
                        ),
                      ),
                    );
                  },
                ),
        ),
        Padding(
          padding: const EdgeInsets.all(14),
          child: Text(
            'Demo schedule for ${selected.month}/${selected.day}. '
            'Blocks are suggestions and can be adjusted.',
            style: const TextStyle(color: Colors.black54, fontSize: 12),
          ),
        ),
      ],
    );
  }
}

class RecommendationsPage extends StatefulWidget {
  final PlannerData data;

  const RecommendationsPage({super.key, required this.data});

  @override
  State<RecommendationsPage> createState() => _RecommendationsPageState();
}

class _RecommendationsPageState extends State<RecommendationsPage> {
  int available = 180;
  bool generated = false;
  List<StudyTask> ranked = [];

  int score(StudyTask t) {
    final days = t.due.difference(DateTime.now()).inDays;

    final urgency = days < 0
        ? 10
        : days == 0
        ? 9
        : days == 1
        ? 8
        : days <= 3
        ? 6
        : 3;

    final effort = t.difficulty == 'Hard'
        ? 3
        : t.difficulty == 'Medium'
        ? 2
        : 1;

    return urgency + t.importance * 2 + effort;
  }

  void generate() {
    ranked = widget.data.tasks.where((t) => !t.done).toList()
      ..sort((a, b) => score(b).compareTo(score(a)));

    setState(() => generated = true);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const PageTitle(
          'AI Recommendations',
          'Understand what to study first and why.',
        ),
        Card(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('How much time can you study today?'),
                DropdownButton<int>(
                  value: available,
                  isExpanded: true,
                  items: [30, 60, 90, 120, 180, 240, 300]
                      .map(
                        (v) => DropdownMenuItem(
                          value: v,
                          child: Text('$v minutes'),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    setState(() => available = v ?? 180);
                  },
                ),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: generate,
                    icon: const Icon(Icons.auto_awesome),
                    label: const Text('Generate Study Plan'),
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Recommended priorities',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
              TextButton(
                onPressed: generate,
                child: const Text('Use baseline'),
              ),
            ],
          ),
        ),
        Expanded(
          child: !generated
              ? const Center(
                  child: Text(
                    'Choose your available time and generate a plan.',
                  ),
                )
              : ranked.isEmpty
              ? const Center(child: Text('No pending tasks. Great work!'))
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  itemCount: ranked.length,
                  itemBuilder: (c, i) {
                    final t = ranked[i];
                    final days = t.due.difference(DateTime.now()).inDays;

                    final reason = days < 0
                        ? 'This task is overdue.'
                        : days <= 1
                        ? 'The deadline is approaching.'
                        : t.importance == 3
                        ? 'It has high importance.'
                        : 'It is a pending task with time to prepare.';

                    final allotted = t.minutes > available
                        ? available
                        : t.minutes;

                    return Card(
                      child: ListTile(
                        isThreeLine: true,
                        leading: CircleAvatar(
                          backgroundColor: lavender,
                          child: Text('${i + 1}'),
                        ),
                        title: Text(t.title),
                        subtitle: Text(
                          '$reason\n'
                          'Suggested focus: $allotted minutes • ${widget.data.courseName(t.course)}',
                        ),
                        trailing: IconButton(
                          icon: const Icon(
                            Icons.check_circle_outline,
                            color: purple,
                          ),
                          onPressed: () => widget.data.toggle(t),
                        ),
                      ),
                    );
                  },
                ),
        ),
        const Padding(
          padding: EdgeInsets.all(14),
          child: Text(
            'Demo recommendation engine: ranks tasks using deadline, '
            'importance and difficulty. Greena can replace this with '
            'the project AI service.',
            style: TextStyle(fontSize: 12, color: Colors.black54),
          ),
        ),
      ],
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
          leading: const Icon(Icons.logout, color: purple),
          title: Text(signingOut ? 'Signing out...' : 'Sign Out'),
          enabled: !signingOut,
          onTap: signingOut ? null : logout,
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
