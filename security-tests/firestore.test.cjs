const fs = require("node:fs");
const path = require("node:path");
const assert = require("node:assert/strict");
const { before, after, test } = require("node:test");

const {
  initializeTestEnvironment,
  assertSucceeds,
  assertFails,
} = require("@firebase/rules-unit-testing");

const {
  doc,
  getDoc,
  setDoc,
  updateDoc,
  deleteDoc,
  serverTimestamp,
  Timestamp,
} = require("firebase/firestore");

let env;

const projectId = "demo-smart-study-planner";

function validTask() {
  return {
    title: "Database Revision",
    courseId: "course1",
    dueAt: Timestamp.fromDate(new Date("2026-12-20")),
    estimatedMinutes: 60,
    difficulty: "Medium",
    importance: 3,
    status: "pending",
    createdAt: serverTimestamp(),
  };
}

function validProfile() {
  return {
    uid: "student1",
    displayName: "Test Student",
    email: "student@example.com",
    role: "student",
    notificationEnabled: true,
    preferences: {
      studyReminders: true,
      dailyStudyMinutes: 180,
    },
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  };
}

before(async () => {
  env = await initializeTestEnvironment({
    projectId,
    firestore: {
      rules: fs.readFileSync(
        path.join(__dirname, "../firestore.rules"),
        "utf8"
      ),
    },
  });

  await env.clearFirestore();

  await env.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();

    await setDoc(
      doc(db, "users/student1"),
      validProfile()
    );

    await setDoc(
      doc(db, "users/student1/tasks/task1"),
      validTask()
    );

    await setDoc(
      doc(db, "users/student1/statistics/progress"),
      {
        totalTasks: 1,
        completedTasks: 0,
        pendingTasks: 1,
        completionPercentage: 0,
      }
    );
  });
});

after(async () => {
  if (env) await env.cleanup();
});

test("Owner can read their profile", async () => {
  const db = env.authenticatedContext("student1").firestore();

  const snapshot = await assertSucceeds(
    getDoc(doc(db, "users/student1"))
  );

  assert.equal(snapshot.exists(), true);
});

test("Owner can create a valid task", async () => {
  const db = env.authenticatedContext("student1").firestore();

  await assertSucceeds(
    setDoc(doc(db, "users/student1/tasks/task2"), validTask())
  );
});

test("Owner can update task status", async () => {
  const db = env.authenticatedContext("student1").firestore();

  await assertSucceeds(
    updateDoc(doc(db, "users/student1/tasks/task1"), {
      status: "completed",
    })
  );
});

test("Unauthenticated user cannot read private tasks", async () => {
  const db = env.unauthenticatedContext().firestore();

  await assertFails(
    getDoc(doc(db, "users/student1/tasks/task1"))
  );
});

test("Another student cannot read private tasks", async () => {
  const db = env.authenticatedContext("student2").firestore();

  await assertFails(
    getDoc(doc(db, "users/student1/tasks/task1"))
  );
});

test("Another student cannot create tasks for the owner", async () => {
  const db = env.authenticatedContext("student2").firestore();

  await assertFails(
    setDoc(doc(db, "users/student1/tasks/unauthorized"), validTask())
  );
});

test("Another student cannot delete the owner's task", async () => {
  const db = env.authenticatedContext("student2").firestore();

  await assertFails(
    deleteDoc(doc(db, "users/student1/tasks/task1"))
  );
});

test("Student cannot escalate their role to admin", async () => {
  const db = env.authenticatedContext("student1").firestore();

  await assertFails(
    updateDoc(doc(db, "users/student1"), {
      role: "admin",
    })
  );
});

test("Invalid task duration is rejected", async () => {
  const db = env.authenticatedContext("student1").firestore();

  await assertFails(
    setDoc(doc(db, "users/student1/tasks/invalid"), {
      ...validTask(),
      estimatedMinutes: -10,
    })
  );
});

test("Invalid task importance is rejected", async () => {
  const db = env.authenticatedContext("student1").firestore();

  await assertFails(
    setDoc(doc(db, "users/student1/tasks/invalidImportance"), {
      ...validTask(),
      importance: 10,
    })
  );
});

test("Invalid study plan budget is rejected", async () => {
  const db = env.authenticatedContext("student1").firestore();

  await assertFails(
    setDoc(doc(db, "users/student1/studyPlans/invalid"), {
      date: Timestamp.now(),
      availableMinutes: -30,
      taskIds: [],
      scheduledBlocks: [],
      generatedAt: serverTimestamp(),
      method: "adaptive",
    })
  );
});

test("Invalid feedback duration is rejected", async () => {
  const db = env.authenticatedContext("student1").firestore();

  await assertFails(
    setDoc(doc(db, "users/student1/feedback/task1"), {
      taskId: "task1",
      courseId: "course1",
      recommendationAccepted: true,
      estimatedMinutes: 60,
      actualMinutes: -20,
      createdAt: serverTimestamp(),
    })
  );
});

test("Owner can read server-generated statistics", async () => {
  const db = env.authenticatedContext("student1").firestore();

  const snapshot = await assertSucceeds(
    getDoc(doc(db, "users/student1/statistics/progress"))
  );

  assert.equal(snapshot.exists(), true);
});

test("Owner cannot manipulate server-generated statistics", async () => {
  const db = env.authenticatedContext("student1").firestore();

  await assertFails(
    updateDoc(doc(db, "users/student1/statistics/progress"), {
      completionPercentage: 100,
    })
  );
});

test("Another student cannot read private statistics", async () => {
  const db = env.authenticatedContext("student2").firestore();

  await assertFails(
    getDoc(doc(db, "users/student1/statistics/progress"))
  );
});