import cv2
import numpy as np
import base64
from flask import Flask, request
from flask_socketio import SocketIO, join_room, leave_room
import time
from collections import deque

try:
    from ultralytics import YOLO
    HAS_YOLO = True
except ImportError:
    HAS_YOLO = False

app = Flask(__name__)
socketio = SocketIO(app, cors_allowed_origins="*")

# --- AI TUNING PARAMETERS ---
LOOK_AHEAD = 5              # Frames for temporal verification (LOOK_AHEAD_FRAMES)
YOLO_FREQ = 5               # Process YOLO every N frames (YOLO_FREQ)
PERSON_CONF = 0.6           # YOLO person detection confidence (YOLO_CONF)
PERSON_MASK_DILATE = 10     # Safety buffer around person mask (PERSON_DILATE_K)

CHALK_DIFF_THRESH = 3       # Sensitivity relative to reference (STABILITY_DIFF_THRESH)
CHALK_PERSIST_THRESH = 50   # Tolerance for jitter relative to future (TEMPORAL_DIFF_THRESH)
CHALK_DILATE = 3            # Stroke thickness expansion (STROKE_DILATION_K)

CANNY_LOW = 50              # Lower = more edges detected (CANNY_THRESH_LOW)
CANNY_HIGH = 100            # Higher = more strict edge detection (CANNY_THRESH_HIGH)

# Stability Buffer (CONF_INC, CONF_DEC, CONF_MAX, STABILITY_THRESH)
CONF_INCREMENT = 0.7        # How fast strokes appear
CONF_DECAY = 1.5            # How fast strokes disappear (prevent ghosting)
CONF_STABLE_LIMIT = 5       # High limit = more stable, slow to appear
CONF_MAX = 30               # Cap for confidence buffer

# Broadcasting Settings
BROADCAST_FREQ = 2          # Emit every N processed frames
TARGET_BOARD_MAX_DIM = 1280 # Rescale board to this max dimension
DIM_SNAP_THRESHOLD = 5      # Snap dimensions within this range to prevent minor resets

# --- CHALK LOGIC GLOBALS ---
model = YOLO('yolov8n-seg.pt') if HAS_YOLO else None

# Session Tracking
# Structure: { room_id: { 'frame_ref': ..., 'accumulated_board': ..., 'buffer': deque, ... } }
sessions = {}
socket_to_room = {}

# Session Tracking
socket_to_room = {}

# Metrics
last_time = time.time()
frame_count = 0
total_in_bytes = 0
total_out_bytes = 0
current_in_bw = 0.0
current_out_bw = 0.0

def snap_dimension(dim, targets=[720, 1080, 1280, 1920]):
    """Snap dimension to nearest target if within threshold"""
    for t in targets:
        if abs(dim - t) <= DIM_SNAP_THRESHOLD:
            return t
    return dim

def get_frame_components(frame_target, frame_ref, frame_future, person_mask):
    """Core extraction logic ported from chalk_visualizer.py"""
    gray_ref = cv2.cvtColor(frame_ref, cv2.COLOR_BGR2GRAY)
    gray_target = cv2.cvtColor(frame_target, cv2.COLOR_BGR2GRAY)
    gray_future = cv2.cvtColor(frame_future, cv2.COLOR_BGR2GRAY)

    # Core extraction: Change relative to start
    diff_appeared = cv2.absdiff(gray_ref, gray_target)
    mask_diff = cv2.threshold(diff_appeared, CHALK_DIFF_THRESH, 255, cv2.THRESH_BINARY)[1]
    
    edges = cv2.Canny(gray_target, CANNY_LOW, CANNY_HIGH)

    # Temporal: Change relative to future (inverted = persistent)
    mask_persistent = cv2.threshold(cv2.absdiff(gray_target, gray_future), CHALK_PERSIST_THRESH, 255, cv2.THRESH_BINARY_INV)[1]

    # Combine for current strokes
    combined = cv2.bitwise_and(edges, mask_persistent)
    combined = cv2.bitwise_and(combined, mask_diff)
    
    # Subtract Person
    valid_area = cv2.bitwise_not(person_mask)
    current_strokes = cv2.bitwise_and(combined, valid_area)
    
    # Minimal cleanup
    if CHALK_DILATE > 0:
        current_strokes = cv2.dilate(current_strokes, np.ones((CHALK_DILATE, CHALK_DILATE), np.uint8), iterations=1)

    return edges, current_strokes

def init_session(room_id, h, w):
    """Initialize or reset a session for a specific room"""
    sessions[room_id] = {
        'frame_ref': None,
        'confidence_buffer': np.zeros((h, w), dtype=np.float32),
        'accumulated_board': np.zeros((h, w), dtype=np.uint8),
        'last_p_mask': np.zeros((h, w), dtype=np.uint8),
        'frame_buffer': deque(maxlen=LOOK_AHEAD + 1),
        'yolo_counter': 0,
        'broadcast_counter': 0,
        'last_roi_str': None
    }
    print(f"Room {room_id} initialized ({w}x{h})")

@socketio.on('connect')
def handle_connect():
    global frame_ref, confidence_buffer, accumulated_board, last_p_mask, frame_buffer
    socketio.last_roi_str = None # Reset ROI memory
    if request.sid in socket_to_room:
        del socket_to_room[request.sid]

@socketio.on('disconnect')
def handle_disconnect():
    if request.sid in socket_to_room:
        room = socket_to_room[request.sid]
        print(f"Faculty disconnected, closing session: {room}")
        if room in sessions:
            del sessions[room]
        del socket_to_room[request.sid]

@socketio.on('start_chalk_session')
def handle_start_session(data):
    room = str(data.get('room'))
    join_room(room)
    socket_to_room[request.sid] = room
    print(f"Faculty session started: {room}")

@socketio.on('join_chalk_room')
def handle_join_room(data):
    room = str(data.get('room'))
    join_room(room)
    print(f"Student joined session: {room}")

@socketio.on('reset_chalk_session')
def handle_reset_session(_):
    room_id = socket_to_room.get(request.sid)
    if room_id and room_id in sessions:
        s = sessions[room_id]
        # Keep the dimensions but wipe the content
        h, w = s['accumulated_board'].shape[:2]
        init_session(room_id, h, w)
        print(f"Manual board reset for room {room_id}")

@socketio.on('image_frame')
def handle_image_frame(data):
    global last_time, frame_count, current_in_bw, current_out_bw, total_in_bytes, total_out_bytes
    try:
        room_id = socket_to_room.get(request.sid)
        if not room_id:
            # Maybe try to get it from payload if registration was skipped
            room_id = str(data.get('room_code'))
            if room_id:
                socket_to_room[request.sid] = room_id
                join_room(room_id)
            else:
                return # No room, nowhere to broadcast

        # 1. Decode Frame
        img_data = data['image']
        global total_in_bytes
        total_in_bytes += len(str(img_data)) # Approximate size of base64 string

        if isinstance(img_data, str):
            img_bytes = base64.b64decode(img_data)
        else:
            img_bytes = img_data
            
        nparr = np.frombuffer(img_bytes, np.uint8)
        frame = cv2.imdecode(nparr, cv2.IMREAD_COLOR)
        
        if frame is None: return

        # 2. Fix Orientation
        no_rotate = data.get('no_rotate', False)
        if not no_rotate:
            frame = cv2.rotate(frame, cv2.ROTATE_90_CLOCKWISE)

        h_orig, w_orig = frame.shape[:2]

        # 3. Handle Perspective Warping (Quad-ROI)
        roi_points = data.get('roi_points')
        if roi_points and len(roi_points) == 4:
            src_pts = np.float32([[p['x'] * w_orig, p['y'] * h_orig] for p in roi_points])
            
            # Calculate ideal aspect ratio from the ROI points to prevent stretching
            roi_w = np.linalg.norm(src_pts[0] - src_pts[1])
            roi_h = np.linalg.norm(src_pts[0] - src_pts[3])
            aspect_ratio = roi_w / roi_h if roi_h > 0 else 1.0

            # Set a high-res target based on this ratio (max TARGET_BOARD_MAX_DIM)
            if aspect_ratio >= 1.0:
                target_w, target_h = TARGET_BOARD_MAX_DIM, int(TARGET_BOARD_MAX_DIM / aspect_ratio)
            else:
                target_w, target_h = int(TARGET_BOARD_MAX_DIM * aspect_ratio), TARGET_BOARD_MAX_DIM

            # Snap dimensions to common values to prevent off-by-one resets
            target_w = snap_dimension(target_w)
            target_h = snap_dimension(target_h)

            dst_pts = np.float32([[0, 0], [target_w, 0], [target_w, target_h], [0, target_h]])
            M = cv2.getPerspectiveTransform(src_pts, dst_pts)
            frame = cv2.warpPerspective(frame, M, (target_w, target_h))
            
            # Reset buffers if the perspective changed significantly
            # Use rounded points to avoid sub-pixel jitter resets
            roi_round = [[round(p['x'], 3), round(p['y'], 3)] for p in roi_points]
            roi_str = str(roi_round)
            
            if room_id in sessions:
                s = sessions[room_id]
                if s.get('last_roi_str') != roi_str:
                    init_session(room_id, target_h, target_w)
                    sessions[room_id]['last_roi_str'] = roi_str
            else:
                init_session(room_id, target_h, target_w)
                sessions[room_id]['last_roi_str'] = roi_str

        h, w = frame.shape[:2]

        # 4. Ensure session exists and matches frame size
        if room_id not in sessions:
            init_session(room_id, h, w)
        else:
            # SIZE SAFETY CHECK: If the physical dimensions changed, we MUST reset
            s = sessions[room_id]
            if s['accumulated_board'].shape[:2] != (h, w):
                old_h, old_w = s['accumulated_board'].shape[:2]
                print(f"Room {room_id} dimension change: ({old_w}x{old_h}) -> ({w}x{h}). Resetting session.")
                init_session(room_id, h, w)
        
        s = sessions[room_id]

        # 5. Temporal Buffer
        s['frame_buffer'].append(frame)
        if len(s['frame_buffer']) <= LOOK_AHEAD:
            return # Wait for look-ahead

        target = s['frame_buffer'][0]
        future = s['frame_buffer'][LOOK_AHEAD]
        
        # Double check buffer consistency
        if target.shape[:2] != (h, w) or future.shape[:2] != (h, w):
            s['frame_buffer'].clear()
            return

        # 5. YOLO Person Masking
        if model and s['yolo_counter'] % YOLO_FREQ == 0:
            res = model.predict(target, classes=[0], conf=PERSON_CONF, verbose=False)
            p_mask = np.zeros((h, w), dtype=np.uint8)
            if res[0].masks:
                for m in res[0].masks.data:
                    m_resized = cv2.resize(m.cpu().numpy(), (w, h))
                    p_mask[m_resized > 0.5] = 255
                s['last_p_mask'] = cv2.dilate(p_mask, np.ones((PERSON_MASK_DILATE, PERSON_MASK_DILATE), np.uint8), iterations=1)
            else:
                s['last_p_mask'] = np.zeros((h, w), dtype=np.uint8)
        s['yolo_counter'] += 1

        # 6. Extract Chalk
        if s['frame_ref'] is None:
            s['frame_ref'] = target.copy()

        edges, cur_strokes = get_frame_components(target, s['frame_ref'], future, s['last_p_mask'])

        # 6.5. Scene Change Detection (Avoid mess on camera jump or file switch)
        # Check if the change relative to reference is too massive (> 40% of board)
        gray_ref = cv2.cvtColor(s['frame_ref'], cv2.COLOR_BGR2GRAY)
        gray_target = cv2.cvtColor(target, cv2.COLOR_BGR2GRAY)
        diff_total = cv2.absdiff(gray_ref, gray_target)
        change_ratio = np.count_nonzero(diff_total > 50) / (h * w)
        
        if change_ratio > 0.4:
            print(f"Scene change detected ({change_ratio:.2%}). Resetting reference for room {room_id}")
            s['frame_ref'] = target.copy()
            s['accumulated_board'].fill(0)
            s['confidence_buffer'].fill(0)
            return

        # 7. Accumulate (Stability logic)
        s['confidence_buffer'][cur_strokes == 255] += CONF_INCREMENT
        s['confidence_buffer'][cur_strokes == 0] -= CONF_DECAY
        s['confidence_buffer'] = np.clip(s['confidence_buffer'], 0, CONF_MAX) 
        s['accumulated_board'][s['confidence_buffer'] >= CONF_STABLE_LIMIT] = 255

        # 7.5. Broadcast to Students (Throttled)
        if s['broadcast_counter'] % BROADCAST_FREQ == 0:
            _, buffer = cv2.imencode('.png', s['accumulated_board'])
            encoded_board = base64.b64encode(buffer).decode('utf-8')
            
            global total_out_bytes
            total_out_bytes += len(encoded_board)
            
            socketio.emit('chalk_update', {'image': encoded_board}, room=room_id)
        s['broadcast_counter'] += 1

        # 8. Visualization (Updates based on specific session)
        accumulated_preview = s['accumulated_board']
        person_mask_preview = s['last_p_mask']

        # 8. Visualization (2x2 Grid)
        # Conditional High-Res for Live Camera, Low-Res for Video File
        is_live = not no_rotate
        std_h = 720 if is_live else 400
        
        cur_h_vis, cur_w_vis = frame.shape[:2]
        std_w = int(std_h * (cur_w_vis / cur_h_vis)) 
        
        # View 1: Original with Grid ROI
        vis_orig = cv2.imdecode(np.frombuffer(img_bytes, np.uint8), cv2.IMREAD_COLOR)
        if not no_rotate:
            vis_orig = cv2.rotate(vis_orig, cv2.ROTATE_90_CLOCKWISE)
        vis_orig = cv2.resize(vis_orig, (w_orig, h_orig))
        
        if roi_points and len(roi_points) == 4:
            pts = np.array([[p['x'] * w_orig, p['y'] * h_orig] for p in roi_points], np.int32)
            cv2.polylines(vis_orig, [pts], True, (255, 255, 0), 2)
            for i, p in enumerate(pts):
                cv2.circle(vis_orig, tuple(p), 5, (0, 255, 0), -1)
                cv2.putText(vis_orig, str(i+1), tuple(p), cv2.FONT_HERSHEY_SIMPLEX, 0.5, (0, 255, 0), 1)

        view1 = cv2.resize(vis_orig, (std_w, std_h))
        overlay = target.copy()
        overlay[edges > 0] = [100, 255, 100] # Green edges
        overlay[person_mask_preview > 0] = [0, 0, 255] # Red person
        view2 = cv2.resize(overlay, (std_w, std_h))
        view3 = cv2.resize(cv2.cvtColor(cur_strokes, cv2.COLOR_GRAY2BGR), (std_w, std_h))
        view4 = cv2.resize(cv2.cvtColor(accumulated_preview, cv2.COLOR_GRAY2BGR), (std_w, std_h))

        # Combine into Grid
        top_row = np.hstack((view1, view2))
        bot_row = np.hstack((view3, view4))
        full_grid = np.vstack((top_row, bot_row))

        # Scaling for display (No scaling for live, half for video)
        if is_live:
            # Maybe slight scale to fit screen if needed, but 1.0 for max res
            full_grid = cv2.resize(full_grid, None, fx=0.6, fy=0.6) 
        else:
            full_grid = cv2.resize(full_grid, None, fx=0.5, fy=0.5)

        # Draw Bandwidth Overlay
        bw_text_in = f"IN: {current_in_bw:.1f} KB/s"
        bw_text_out = f"OUT: {current_out_bw:.1f} KB/s"
        
        cv2.putText(full_grid, bw_text_in, (30, 50), cv2.FONT_HERSHEY_SIMPLEX, 1.2, (0, 255, 0), 3)
        cv2.putText(full_grid, bw_text_out, (30, 100), cv2.FONT_HERSHEY_SIMPLEX, 1.2, (0, 165, 255), 3)

        # 9. Metrics
        frame_count += 1
        now = time.time()
        if now - last_time >= 1.0:
            elapsed = now - last_time
            print(f"REAL-TIME AI FPS: {frame_count / elapsed:.2f}")
            
            current_in_bw = (total_in_bytes / 1024) / elapsed
            current_out_bw = (total_out_bytes / 1024) / elapsed
            
            total_in_bytes = 0
            total_out_bytes = 0
            frame_count = 0
            last_time = now

        # 10. Show
        cv2.imshow("CHALK AI PRO SERVER", full_grid)
        cv2.waitKey(1)

    except Exception as e:
        print(f"Detailed Error: {e}")

if __name__ == "__main__":
    print("Starting CHALK AI PRO Server...")
    socketio.run(app, host='0.0.0.0', port=5000, debug=False)
