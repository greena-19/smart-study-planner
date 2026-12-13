
import 'package:flutter/material.dart';

class PlannerScreen extends StatefulWidget {
  const PlannerScreen({super.key});

  @override
  State<PlannerScreen> createState() => _PlannerScreenState();
}

class _PlannerScreenState extends State<PlannerScreen> {
  final Color purple = const Color(0xFF8064C8);

  int selectedDay = DateTime.now().weekday - 1;

  final List<Map<String, dynamic>> sessions = [
    {
      'title': 'Flutter Development',
      'time': '9:00 AM - 10:30 AM',
      'subject': 'Mobile App Development',
      'color': Colors.deepPurple,
    },
    {
      'title': 'Machine Learning',
      'time': '11:00 AM - 12:00 PM',
      'subject': 'AI and ML',
      'color': Colors.orange,
    },
    {
      'title': 'Cybersecurity Review',
      'time': '2:00 PM - 3:00 PM',
      'subject': 'Network Security',
      'color': Colors.teal,
    },
  ];

  final titleController = TextEditingController();
  final subjectController = TextEditingController();
  final timeController = TextEditingController();

  @override
  void dispose() {
    titleController.dispose();
    subjectController.dispose();
    timeController.dispose();
    super.dispose();
  }

  void addSession() {
    titleController.clear();
    subjectController.clear();
    timeController.clear();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add Study Session'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleController,
              decoration: const InputDecoration(
                labelText: 'Session Title',
              ),
            ),
            TextField(
              controller: subjectController,
              decoration: const InputDecoration(
                labelText: 'Subject',
              ),
            ),
            TextField(
              controller: timeController,
              decoration: const InputDecoration(
                labelText: 'Study Time',
                hintText: 'e.g. 4:00 PM - 5:00 PM',
              ),
            ),
          ],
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
                  timeController.text.trim().isEmpty) {
                return;
              }

              setState(() {
                sessions.add({
                  'title': titleController.text.trim(),
                  'subject': subjectController.text.trim(),
                  'time': timeController.text.trim(),
                  'color': Colors.deepPurple,
                });
              });

              Navigator.pop(context);
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

    return Scaffold(
      backgroundColor: const Color(0xFFF8F6FF),

      appBar: AppBar(
        title: const Text(
          'Study Planner',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: const Color(0xFFF8F6FF),
      ),

      floatingActionButton: FloatingActionButton(
        onPressed: addSession,
        backgroundColor: purple,
        foregroundColor: Colors.white,
        child: const Icon(Icons.add),
      ),

      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Plan Your Week 📚',
              style: TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 8),

            const Text(
              'Organize your study sessions effectively.',
              style: TextStyle(color: Colors.grey),
            ),

            const SizedBox(height: 25),

            const Text(
              'Select a Day',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 15),

            Row(
              children: List.generate(7, (index) {
                return Expanded(
                  child: GestureDetector(
                    onTap: () {
                      setState(() {
                        selectedDay = index;
                      });
                    },
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      decoration: BoxDecoration(
                        color: selectedDay == index
                            ? purple
                            : Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        children: [
                          Text(
                            days[index],
                            style: TextStyle(
                              fontSize: 12,
                              color: selectedDay == index
                                  ? Colors.white
                                  : Colors.black,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Icon(
                            Icons.circle,
                            size: 8,
                            color: selectedDay == index
                                ? Colors.white
                                : Colors.transparent,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ),

            const SizedBox(height: 30),

            const Text(
              "Today's Schedule",
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 15),

            if (sessions.isEmpty)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(25),
                  child: Text('No study sessions yet.'),
                ),
              ),

            ...sessions.asMap().entries.map((entry) {
              final index = entry.key;
              final session = entry.value;

              return Card(
                color: Colors.white,
                elevation: 0,
                margin: const EdgeInsets.only(bottom: 15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                child: ListTile(
                  contentPadding: const EdgeInsets.all(12),

                  leading: Container(
                    width: 5,
                    height: 55,
                    decoration: BoxDecoration(
                      color: session['color'] as Color,
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),

                  title: Text(
                    session['title'] as String,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  subtitle: Text(
                    '${session['subject']}\n${session['time']}',
                  ),

                  isThreeLine: true,

                  trailing: IconButton(
                    icon: const Icon(
                      Icons.delete_outline,
                      color: Colors.red,
                    ),
                    onPressed: () {
                      setState(() {
                        sessions.removeAt(index);
                      });
                    },
                  ),
                ),
              );
            }),

            const SizedBox(height: 20),

            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFFEDE5FF),
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.lightbulb_outline,
                    color: Color(0xFF8064C8),
                    size: 30,
                  ),
                  SizedBox(height: 10),
                  Text(
                    'Study Tip',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: 6),
                  Text(
                    'Take short breaks between study sessions '
                    'to improve concentration and productivity.',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
