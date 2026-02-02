import cv2
import numpy as np
import argparse
import os
import time
import tracemalloc
import statistics
from tqdm import tqdm

try:
    from ultralytics import YOLO
    HAS_YOLO = True
except ImportError:
    HAS_YOLO = False

# --- TUNABLE PARAMETERS ---
# ROI Selection
ROI_SELECT_FRAME_ID = 50

# Extraction Thresholds
CANNY_THRESH_LOW = 100
CANNY_THRESH_HIGH = 150
TEMPORAL_DIFF_THRESH = 50
STABILITY_DIFF_THRESH = 5
STROKE_DILATION_K = 3

# Temporal Depth
LOOK_AHEAD_FRAMES = 5

# YOLO Settings
YOLO_MODEL_PATH = 'yolov8n-seg.pt'
YOLO_CONF = 0.6
YOLO_FREQ = 5
PERSON_DILATE_K = 10
# Stability Buffer
CONF_INC = 1.0
CONF_DEC = 1.5
CONF_MAX = 30
STABILITY_THRESH = 10

# Preview Settings
PREVIEW_MAX_H = 900
PREVIEW_MAX_W = 1600
# ---------------------------

def select_roi_interactively(video_path, frame_id=ROI_SELECT_FRAME_ID):
    cap = cv2.VideoCapture(video_path)
    if not cap.isOpened(): return None
    cap.set(cv2.CAP_PROP_POS_FRAMES, frame_id)
    ret, frame = cap.read()
    cap.release()
    if not ret: return None
    
    print("\n--- Visualizer ROI Selection ---")
    roi = cv2.selectROI("Select Area of Interest", frame, fromCenter=False, showCrosshair=True)
    cv2.destroyAllWindows()
    return roi if (roi[2] > 0 and roi[3] > 0) else None

def get_frame_components(frame_target, frame_ref, frame_future, person_mask, roi=None):
    """Returns (frame_target, edges, person_mask, current_strokes)"""
    # Use full frames now
    f_target, f_ref, f_future = frame_target, frame_ref, frame_future
    p_mask = person_mask if person_mask is not None else np.zeros(frame_target.shape[:2], dtype=np.uint8)

    # Core extraction logic
    gray_ref = cv2.cvtColor(f_ref, cv2.COLOR_BGR2GRAY)
    gray_target = cv2.cvtColor(f_target, cv2.COLOR_BGR2GRAY)
    diff_appeared = cv2.absdiff(gray_ref, gray_target)
    edges = cv2.Canny(gray_target, CANNY_THRESH_LOW, CANNY_THRESH_HIGH)

    # Temporal
    gray_future = cv2.cvtColor(f_future, cv2.COLOR_BGR2GRAY)
    mask_persistent = cv2.threshold(cv2.absdiff(gray_target, gray_future), TEMPORAL_DIFF_THRESH, 255, cv2.THRESH_BINARY_INV)[1]

    # Combine for current strokes
    combined = cv2.bitwise_and(edges, mask_persistent)
    combined = cv2.bitwise_and(combined, cv2.threshold(diff_appeared, STABILITY_DIFF_THRESH, 255, cv2.THRESH_BINARY)[1])
    
    # Subtract Person
    valid_area = cv2.bitwise_not(p_mask)
    current_strokes = cv2.bitwise_and(combined, valid_area)
    
    # Apply ROI filtering if provided
    if roi:
        x, y, w, h = roi
        roi_mask = np.zeros(current_strokes.shape, dtype=np.uint8)
        roi_mask[y:y+h, x:x+w] = 255
        current_strokes = cv2.bitwise_and(current_strokes, roi_mask)

    # Cleanup
    current_strokes = cv2.dilate(current_strokes, np.ones((STROKE_DILATION_K, STROKE_DILATION_K), np.uint8), iterations=1)

    return f_target, edges, p_mask, current_strokes

def run_visualizer(video_path, output_path="chalk_visualizer_output.mp4"):
    cap = cv2.VideoCapture(video_path)
    if not cap.isOpened(): return
    
    total_frames = int(cap.get(cv2.CAP_PROP_FRAME_COUNT))
    width = int(cap.get(cv2.CAP_PROP_FRAME_WIDTH))
    height = int(cap.get(cv2.CAP_PROP_FRAME_HEIGHT))
    fps = cap.get(cv2.CAP_PROP_FPS)
    
    roi = select_roi_interactively(video_path)
    if not roi: return
    x, y, w, h = roi

    # Buffers (Full Frame)
    confidence_buffer = np.zeros((height, width), dtype=np.float32)
    accumulated_board = np.zeros((height, width), dtype=np.uint8)
    
    # YOLO
    model = YOLO(YOLO_MODEL_PATH) if HAS_YOLO else None
    last_p_mask = np.zeros((height, width), dtype=np.uint8)

    # Reference
    cap.set(cv2.CAP_PROP_POS_FRAMES, 0)
    ret, frame_ref = cap.read()
    
    # Video Writer (Full Frame)
    fourcc = cv2.VideoWriter_fourcc(*'mp4v')
    out_video = cv2.VideoWriter(output_path, fourcc, fps, (width, height))

    # Metrics
    tracemalloc.start()
    frame_times = []
    start_total_time = time.time()
    
    # Simple buffer for temporal
    buffer = []
    cap.set(cv2.CAP_PROP_POS_FRAMES, 0)
    for _ in range(LOOK_AHEAD_FRAMES + 1):
        ret, f = cap.read()
        if not ret: break
        buffer.append(f)

    frame_count = 0
    pbar = tqdm(total=total_frames)
    
    try:
        while len(buffer) > LOOK_AHEAD_FRAMES:
            target = buffer[0]
            future = buffer[LOOK_AHEAD_FRAMES]
            
            t0 = time.time()

            # YOLO update
            if model and frame_count % YOLO_FREQ == 0:
                res = model.predict(target, classes=[0], conf=YOLO_CONF, verbose=False)
                p_mask = np.zeros((height, width), dtype=np.uint8)
                if res[0].masks:
                    for m in res[0].masks.data:
                        m_resized = cv2.resize(m.cpu().numpy(), (width, height))
                        p_mask[m_resized > 0.5] = 255
                    last_p_mask = cv2.dilate(p_mask, np.ones((PERSON_DILATE_K, PERSON_DILATE_K), np.uint8), iterations=1)
                else:
                    last_p_mask = np.zeros((height, width), dtype=np.uint8)

            # Get components (Full Frame)
            orig_frame, edges, p_mask, cur_strokes = get_frame_components(target, frame_ref, future, last_p_mask, roi)

            # Accumulate (Stability)
            confidence_buffer[cur_strokes == 255] += CONF_INC
            confidence_buffer[cur_strokes == 0] -= CONF_DEC
            confidence_buffer = np.clip(confidence_buffer, 0, CONF_MAX)
            accumulated_board[confidence_buffer >= STABILITY_THRESH] = 255
            
            frame_times.append(time.time() - t0)

            # --- PREPARE 2x2 GRID PREVIEW ---
            # 1. Top Left: Original Full Frame
            view1 = orig_frame.copy()
            cv2.putText(view1, "1. ORIGINAL", (10, 30), cv2.FONT_HERSHEY_SIMPLEX, 0.7, (0, 255, 0), 2)

            # 2. Top Right: Overlay (Edges in Green + Person in Red)
            view2 = orig_frame.copy()
            view2[edges > 0] = [0, 255, 0]
            red_mask = np.zeros_like(view2)
            red_mask[p_mask > 0] = [0, 0, 255]
            view2 = cv2.addWeighted(view2, 0.7, red_mask, 0.3, 0)
            cv2.putText(view2, "2. OVERLAY (EDGE:GRN, PERSON:RED)", (10, 30), cv2.FONT_HERSHEY_SIMPLEX, 0.7, (255, 255, 255), 2)

            # 3. Bottom Left: Person Mask
            view3 = cv2.cvtColor(p_mask, cv2.COLOR_GRAY2BGR)
            cv2.putText(view3, "3. PERSON MASK", (10, 30), cv2.FONT_HERSHEY_SIMPLEX, 0.7, (0, 0, 255), 2)

            # 4. Bottom Right: Stable Strokes (The Output)
            view4 = cv2.cvtColor(accumulated_board, cv2.COLOR_GRAY2BGR)
            cv2.putText(view4, "4. FINAL TEXT (STABLE)", (10, 30), cv2.FONT_HERSHEY_SIMPLEX, 0.7, (255, 255, 255), 2)

            # Combine into 2x2 Grid
            top_row = np.hstack((view1, view2))
            bot_row = np.hstack((view3, view4))
            full_grid = np.vstack((top_row, bot_row))

            # Scale down for display if too big
            disp_h, disp_w = full_grid.shape[:2]
            if disp_h > PREVIEW_MAX_H or disp_w > PREVIEW_MAX_W:
                scale = min(PREVIEW_MAX_H/disp_h, PREVIEW_MAX_W/disp_w)
                full_grid = cv2.resize(full_grid, None, fx=scale, fy=scale)

            # --- OUTPUT LOGIC ---
            # Final Binary View (for Video/Image)
            view_final = cv2.cvtColor(accumulated_board, cv2.COLOR_GRAY2BGR)
            
            # Save binary strokes to video
            out_video.write(view_final)

            # Show rich 2x2 debug grid in preview window
            cv2.imshow("Chalk Extraction Visualizer (Strokes: Bottom-Right)", full_grid)
            
            if cv2.waitKey(1) & 0xFF == ord('q'):
                break

            # Move buffer
            buffer.pop(0)
            ret, next_f = cap.read()
            if ret: buffer.append(next_f)
            frame_count += 1
            pbar.update(1)
            
    finally:
        pbar.close()
        cap.release()
        out_video.release()
        cv2.destroyAllWindows()

    total_duration = time.time() - start_total_time
    _, peak_mem = tracemalloc.get_traced_memory()
    tracemalloc.stop()

    # Save final images
    final_img_path = output_path.replace('.mp4', '.png')
    cv2.imwrite(final_img_path, accumulated_board)
    print(f"✔ Final stroke image: {final_img_path}")

    orig_img_path = output_path.replace('.mp4', '_orig.png')
    # Save the last target frame processed (or frame_ref for a clean background, but target shows total content)
    # Using 'target' from the last iteration
    if 'target' in locals():
        cv2.imwrite(orig_img_path, target)
        print(f"✔ Final original image: {orig_img_path}")

    # Metrics Summary
    print("\n" + "="*30)
    print(" PERFORMANCE SUMMARY (CHALK VISUALIZER)")
    print("="*30)
    if frame_times:
        print(f"✔ Runtime (mean): {statistics.mean(frame_times)*1000:.2f} ms")
        print(f"✔ Runtime (std):  {statistics.stdev(frame_times)*1000:.2f} ms")
        print(f"✔ FPS:            {len(frame_times)/total_duration:.2f}")
    print(f"✔ Peak memory:    {peak_mem / (1024*1024):.2f} MB")
    
    if os.path.exists(output_path):
        out_size = os.path.getsize(output_path)
        print(f"✔ Output size:    {out_size / 1024:.2f} KB ({output_path})")
    print("="*30)

if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--input", type=str, required=True)
    parser.add_argument("--output", type=str, default="chalk_visualizer_output.mp4")
    args = parser.parse_args()
    run_visualizer(args.input, args.output)
