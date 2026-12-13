const { onDocumentCreated, onDocumentUpdated } =
  require("firebase-functions/v2/firestore");

const { initializeApp } = require("firebase-admin/app");
const { getFirestore, FieldValue } =
  require("firebase-admin/firestore");

initializeApp();

const db = getFirestore();

async function updateStudyProgress(uid) {
  const userRef = db.collection("users").doc(uid);

  await db.runTransaction(async (transaction) => {
    const tasks = await transaction.get(
      userRef.collection("tasks")
    );

    const total = tasks.size;

    const completed = tasks.docs.filter(
      (doc) => doc.data().status === "completed"
    ).length;

    transaction.set(
      userRef.collection("statistics").doc("progress"),
      {
        totalTasks: total,
        completedTasks: completed,
        pendingTasks: total - completed,
        completionPercentage:
          total === 0 ? 0 : Math.round(completed / total * 100),
        updatedAt: FieldValue.serverTimestamp(),
      }
    );
  });
}

// Function 1: Triggered when a new task is created.
exports.onTaskCreated = onDocumentCreated(
  "users/{uid}/tasks/{taskId}",
  async (event) => {
    if (!event.data) return;

    await updateStudyProgress(event.params.uid);

    console.log("Task created. Study progress updated.");
  }
);

// Function 2: Triggered when a task's status changes.
exports.onTaskCompleted = onDocumentUpdated(
  "users/{uid}/tasks/{taskId}",
  async (event) => {
    if (!event.data) return;

    const before = event.data.before.data();
    const after = event.data.after.data();

    if (before.status === after.status) return;

    await updateStudyProgress(event.params.uid);

    console.log("Task status changed. Study progress updated.");
  }
);