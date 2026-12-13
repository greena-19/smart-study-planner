
import 'package:flutter/material.dart';

class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  final List<Map<String, dynamic>> tasks = [
    {
      'title': 'Flutter Assignment',
      'subject': 'Mobile App Development',
      'date': 'Dec 11',
      'priority': 'High',
      'completed': false,
    },
    {
      'title': 'Project Submission',
      'subject': 'Machine Learning',
      'date': 'Dec 13',
      'priority': 'Medium',
      'completed': false,
    },
    {
      'title': 'Final Review',
      'subject': 'Cybersecurity',
      'date': 'Dec 15',
      'priority': 'High',
      'completed': false,
    },
  ];

  final titleController = TextEditingController();
  final subjectController = TextEditingController();

  String priority = 'Medium';
  DateTime? dueDate;

  @override
  void dispose() {
    titleController.dispose();
    subjectController.dispose();
    super.dispose();
  }

  void addTask() {
    titleController.clear();
    subjectController.clear();
    priority = 'Medium';
    dueDate = null;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Add New Task'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: titleController,
                      decoration: const InputDecoration(
                        labelText: 'Task Title',
                      ),
                    ),
                    TextField(
                      controller: subjectController,
                      decoration: const InputDecoration(
                        labelText: 'Subject',
                      ),
                    ),
                    const SizedBox(height: 15),
                    DropdownButtonFormField<String>(
                      initialValue: priority,
                      decoration: const InputDecoration(
                        labelText: 'Priority',
                      ),
                      items: ['Low', 'Medium', 'High']
                          .map((item) {
                        return DropdownMenuItem(
                          value: item,
                          child: Text(item),
                        );
                      }).toList(),
                      onChanged: (value) {
                        setDialogState(() {
                          priority = value!;
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    TextButton.icon(
                      onPressed: () async {
                        final selected = await showDatePicker(
                          context: context,
                          initialDate: DateTime.now(),
                          firstDate: DateTime.now(),
                          lastDate: DateTime(2035),
                        );

                        if (selected != null) {
                          setDialogState(() {
                            dueDate = selected;
                          });
                        }
                      },
                      icon: const Icon(Icons.calendar_month),
                      label: Text(
                        dueDate == null
                            ? 'Choose Due Date'
                            : '${dueDate!.month}/${dueDate!.day}/${dueDate!.year}',
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () {
                    if (titleController.text.trim().isEmpty ||
                        subjectController.text.trim().isEmpty ||
                        dueDate == null) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Please complete all fields and choose a date.',
                          ),
                        ),
                      );
                      return;
                    }

                    setState(() {
                      tasks.add({
                        'title': titleController.text.trim(),
                        'subject': subjectController.text.trim(),
                        'date':
                            '${dueDate!.month}/${dueDate!.day}/${dueDate!.year}',
                        'priority': priority,
                        'completed': false,
                      });
                    });

                    Navigator.pop(context);
                  },
                  child: const Text('Add Task'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    const purple = Color(0xFF8064C8);

    return Scaffold(
      backgroundColor: const Color(0xFFF8F6FF),
      appBar: AppBar(
        title: const Text(
          'My Tasks',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: const Color(0xFFF8F6FF),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: addTask,
        backgroundColor: purple,
        foregroundColor: Colors.white,
        child: const Icon(Icons.add),
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${tasks.where((task) => !task['completed']).length} Pending Tasks',
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Stay organized and complete your goals.',
              style: TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 20),
            Expanded(
              child: tasks.isEmpty
                  ? const Center(child: Text('No tasks yet. Add one!'))
                  : ListView.builder(
                      itemCount: tasks.length,
                      itemBuilder: (context, index) {
                        final task = tasks[index];
                        final completed = task['completed'] as bool;

                        return Card(
                          color: Colors.white,
                          elevation: 0,
                          margin: const EdgeInsets.only(bottom: 12),
                          child: CheckboxListTile(
                            activeColor: purple,
                            value: completed,
                            onChanged: (value) {
                              setState(() {
                                task['completed'] = value!;
                              });
                            },
                            title: Text(
                              task['title'],
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                decoration: completed
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                            ),
                            subtitle: Text(
                              '${task['subject']}\nDue: ${task['date']}  |  ${task['priority']} Priority',
                            ),
                            isThreeLine: true,
                            secondary: IconButton(
                              icon: const Icon(
                                Icons.delete_outline,
                                color: Colors.red,
                              ),
                              onPressed: () {
                                setState(() {
                                  tasks.removeAt(index);
                                });
                              },
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
