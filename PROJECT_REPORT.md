# Smart Classroom - Comprehensive Project Report

## 1. Project Overview
**Smart Classroom** is a next-generation interactive learning platform designed to bridge the gap between physical and digital classrooms. It provides a real-time collaborative environment where faculty can deliver lectures using a digital whiteboard, share study materials, and automatically track student participation with high-resolution metrics.

---

## 2. System Architecture
The system follows a **Hybrid Cloud-Edge Architecture**:
- **Client Side**: Cross-platform Flutter application (iOS, Android, Web, Windows).
- **Persistent Storage (MySQL)**: Hosted via XAMPP/PHP, managing user profiles, course structures, and attendance records.
- **Real-time Engine (Supabase)**: Utilizing WebSockets for low-latency stroke broadcasting and global notification signals.
- **Media Storage**: Supabase Storage for hosting rich media like PDFs and lecture backgrounds.

---

## 3. Key Modules & Features

### 3.1 Interactive Digital Whiteboard
- **High-Precision Drawing**: Implements coordinate normalization using `GlobalKey` to ensure strokes remain aligned across varying screen sizes and aspect ratios.
- **Layered Content**: Supports drawing over multiple layers—Solid Colors, Images, and Multi-page PDF documents.
- **Broadcast Protocol**: Custom JSON-based protocol for sharing `DrawingPoint` and `DrawingStroke` data in real-time.
- **Playback Engine**: Re-animates past lectures using original timestamps, preserving the pedagogical flow for students watching recorded sessions.

### 3.2 Automated Attendance Tracking
- **Zero-Action Attendance**: Students are logged automatically upon entering a classroom.
- **High-Resolution Metrics**: Tracks participation in **Seconds** (using `TIMESTAMPDIFF` in MySQL) to provide faculty with granular engagement data.
- **Faculty Analytics**: A dedicated reporting dashboard showing student names, email initials for unidentified users, and precise stay duration.

### 3.3 Real-time Session Control
- **Dynamic Dashboard**: Homepages for both students and faculty update instantly when a new lecture starts or ends, powered by a global broadcast channel.
- **Session Termination**: Faculty can "End" a session, which instantly triggers a `lecture-ended` signal to kick all connected students out and protect session integrity.

---

## 4. Technical Implementation Details

### 4.1 Frontend (Flutter/Dart)
- **State Management**: Uses `StatefulWidget` with optimized `setState` calls for high-frequency drawing updates.
- **Coordinate Transformation**: 
  ```dart
  RenderBox renderBox = _canvasKey.currentContext?.findRenderObject() as RenderBox;
  Offset localPosition = renderBox.globalToLocal(details.globalPosition);
  ```
- **Animation Loop**: Custom asynchronous loops for historical stroke playback with `Future.delayed`.

### 4.2 Backend (PHP/MySQL)
- **API Architecture**: Action-based REST API (`api.php`) handling CRUD operations for the relational database.
- **Security**: Implements `password_hash` for secure credential storage.

### 4.3 Real-time Layer (Supabase/WebSockets)
- **Channels**: Grouped by `lecture_id` to ensure isolation between classrooms.
- **Broadcasting**: Real-time events (`stroke`, `undo`, `clear`, `bg_change`) are ephemeral for speed, while strokes are periodically persisted for history.

---

## 5. Database Schema (MySQL)

### Tables:
1. **`students`**: `student_id`, `name`, `email`, `cgpa`, `semester`, `password_hash`.
2. **`faculty`**: `faculty_id`, `faculty_name`, `email`, `qualification`, `experience`, `specialization`.
3. **`courses`**: `course_id`, `course_name`, `course_duration`, `faculty_id`.
4. **`lectures`**: `lecture_id`, `lecture_name`, `date`, `mode` (0: Recorded, 1: Live, 2: Over).
5. **`lecture_attendance`**: `attendance_id`, `lecture_id`, `student_id`, `join_time`, `leave_time`, `duration_seconds`.
6. **`lecutre_strokes`**: (MySQL/Supabase) `stroke_id`, `lecture_id`, `strokes_data` (JSON).

---

## 6. Data Flow Analysis (for DFD)

### Level 0 (Context Diagram)
- **Input**: Faculty provides lecture content; Students provide attendance events and enrollment requests.
- **Output**: System provides real-time whiteboard view, attendance reports, and course dashboards.

### Level 1 (Process Flow)
1. **User Auth**: Validate credentials against MySQL.
2. **Classroom Sync**: Broadcast stroke streams and background changes via WebSockets.
3. **Analytics Pipeline**: Calculate stay duration on `onDispose` events in the classroom and store in MySQL.
4. **Auto-Update**: Broadcast global signals on 'global_updates' channel to refresh all open dashboards.

---

## 7. Future Enhancements
- **Face Recognition Attendance**: Adding a computer vision layer to verify student presence.
- **AI Lecture Summarization**: Using transcriptions to generate automated notes.
- **In-Canvas Quizzing**: Real-time interactive polls for better engagement.

---
*Report Generated: 2025-12-28*
