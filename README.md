# ETH-IP-24 — Autonomous Line-Following & Ball-Shooting Robot

Arduino C/C++ firmware and bench-testing suite developed for the **ETH Zurich *Innovationsprojekt 2024* (ETH-IP-24)** competition. The robot autonomously follows an optical track using a 5-channel infrared reflectance array, detects track markers via a line-pattern state machine, actuates a mechanical station lever, and executes an 8-station ball-shooting sequence with a PWM-driven flywheel launcher and servo-controlled aim and feeder mechanisms.

---

## Hardware Architecture & Pinout

The firmware targets the **Arduino Uno** family (**Uno R3**, **Uno R4 Minima**, and **Uno R4 WiFi**) paired with an **Adafruit Motor Shield V2** over I²C.

| Subsystem | Component / Symbol | Pin / Interface | Notes |
| :--- | :--- | :--- | :--- |
| **Drive Motors** | Right motor (`MOTOR_RIGHT`) | Motor Shield **M1** (I²C) | Differential drive via `Adafruit_MotorShield` (`SDA`/`SCL`) |
| | Left motor (`MOTOR_LEFT`) | Motor Shield **M3** (I²C) | Auxiliary ports `M2` (`MOTOR_1`) and `M4` (`MOTOR_2`) defined but unused in main loop |
| **Line Sensor Array** | 5× Pololu QTR-RC (`QTR_1` … `QTR_5`) | **D4, D8, D7, D6, D5** | Ordered sensor index `0`→`4` (`QTR_1`=`D4`, `QTR_2`=`D8`, `QTR_3`=`D7`, `QTR_4`=`D6`, `QTR_5`=`D5`) |
| | IR Emitter (`QTR_EMITTER`) | **D12** | Controls QTR-RC IR LED emitter bank |
| **Ball Counter** | 1× Pololu QTR-RC (`qtrcounter`) | **D2** | Detects launched balls (`THRESHOLDcounter = 1900`, stops at 5 balls or 20 s timeout) |
| **Ball Launcher** | Flywheel PWM (`shootPin1` / `shootPin2`) | **D3** (PWM) | Open-loop `analogWrite` duty cycle (`0–255`) |
| | Tachometer / Encoder (`measureRPM()`) | **D1** (Interrupt) | `RISING` edge interrupt, 6 pulses/rev (used by optional closed-loop `shootingPD()`) |
| **Servos** | Launch angle (`winkel`) | **D9** | `1200 µs` rest; `685–1265 µs` per-station firing angles |
| | Ball feeder (`kaugummi`) | **D10** | `1111 µs` idle; `1030 µs` feeding |
| | Station lever (`hebel`) | **D11** | `1450 µs` / `1400 µs` upright (90°); `500 µs` deployed (0°) |
| **ToF Lasers *(Optional)*** | Left `Adafruit_VL53L0X` (`laser1`) | `XSHUT_PIN1` = **D1**, I²C **`0x30`** | Dual-ToF alignment helpers (`lasersetup()`, `lasercentering()`); inactive in final competition loop |
| | Right `Adafruit_VL53L0X` (`laser2`) | `XSHUT_PIN2` = **D2**, I²C **`0x31`** | Shares `D1`/`D2` with tachometer & ball counter — do not wire simultaneously |
| **Status LED** | Built-in indicator (`LED_BUILTIN`) | **D13** | Solid during QTR calibration and `goal` state; rapid strobe on ToF init failure |

---

## Repository Structure

```text
ETH-IP-24/
├── .gitignore
├── README.md
├── firmware/
│   └── IP24-Skript/                  # Main competition firmware (Arduino multi-file sketch)
│       ├── IP24-Skript.ino           # setup(), main loop(), line-status & 8-station state machine
│       ├── 01_MotorShield.ino        # Motor Shield V2 init and differential drive speed mapping
│       ├── 02_DriveLine.ino          # QTR-RC init, calibration, PID/PD updates, pattern classifier
│       ├── 03_Defines.h              # Pinout, controller gains, hardware objects, state enums
│       ├── 04_centeringPID.ino       # Weighted-error spin-centering PID routine
│       ├── 05_TurningFunctions.ino   # Line-aligned 90° turns, timed turns, PD positioning turns
│       ├── 06_RandomFunctions.ino    # Launcher, ball counter, servo init, RPM & ToF helpers
│       ├── 07_followingPID.ino       # Forward/reverse fine-positioning PID/PD driving routines
│       └── sketch.yaml               # arduino-cli build profiles (uno, minima, unor4wifi)
├── tools/                            # Standalone hardware calibration & bench-test sketches
│   ├── esc_calibration/esc_calibration.ino
│   ├── flywheel_rpm_pid/flywheel_rpm_pid.ino
│   ├── laser_tof_test/laser_tof_test.ino
│   ├── motor_shield_test/motor_shield_test.ino
│   ├── qtr_ball_counter/qtr_ball_counter.ino
│   ├── qtr_line_debug/qtr_line_debug.ino
│   ├── rpm_measurement/rpm_measurement.ino
│   ├── servo_calibration/servo_calibration.ino
│   ├── shooter_pwm_test/shooter_pwm_test.ino
│   └── shooter_serial_tuner/shooter_serial_tuner.ino
├── prototypes/                       # Compiling R&D experiments (not deployed in competition)
│   ├── imu_dead_reckoning/imu_dead_reckoning.ino
│   └── kalman_filter_demo/kalman_filter_demo.ino
└── scripts/
    └── verify_builds.sh              # arduino-cli build smoke test across all sketches
```

### Tools & Prototypes

| Sketch | Category | Purpose |
| :--- | :--- | :--- |
| `tools/esc_calibration` | Tool | Arms an ESC on `D10` (`1000 µs` for 2 s) and maps Serial `0–100` throttle input to `1000–2000 µs`. |
| `tools/flywheel_rpm_pid` | Tool | Bench test for closed-loop PID flywheel RPM regulation using a 6-pulse/rev interrupt encoder. |
| `tools/laser_tof_test` | Tool | Initializes dual `VL53L0X` ToF sensors (`XSHUT` `D1`/`D2`, I²C `0x30`/`0x31`, high-speed mode) and streams ranges. |
| `tools/motor_shield_test` | Tool | Basic Adafruit Motor Shield V2 bring-up driving DC motor channels (`M1`–`M4`) at voltage-scaled PWM. |
| `tools/qtr_ball_counter` | Tool | Reads the single-channel QTR-RC ball counter on `D2` (threshold `2000`) and logs raw readings & counts up to 5. |
| `tools/qtr_line_debug` | Tool | Calibrates the 5-channel QTR-RC array (`D4`/`D8`/`D7`/`D6`/`D5`, emitter `D12`) and prints raw values + line position. |
| `tools/rpm_measurement` | Tool | Standalone tachometer test counting `RISING` encoder pulses on `D1` (6 pulses/rev) and reporting RPM. |
| `tools/servo_calibration` | Tool | Holds `kaugummi` (`D10`) at `1111 µs` and cycles `winkel` (`D9`) and `hebel` (`D11`) between `500 µs` and `1400 µs` for mechanical alignment. |
| `tools/shooter_pwm_test` | Tool | Minimal open-loop PWM output test on `D3`, converting a target voltage (`0–5 V`) to an 8-bit duty cycle. |
| `tools/shooter_serial_tuner` | Tool | Interactive Serial tuner accepting `throttle,angle_us` pairs to live-tune flywheel PWM (`D3`), `winkel` (`D9`), and `kaugummi` (`D10`). |
| `prototypes/imu_dead_reckoning` | Prototype | Complementary-filter dead-reckoning experiment using an L3GD20 gyro (`0x69`) and LSM303 accelerometer against anchor points. |
| `prototypes/kalman_filter_demo` | Prototype | Standalone 1D angle/gyro-bias Kalman filter demo outputting fused estimates at `115200` baud. |

---

## Firmware Overview

### 1. Startup & Sensor Calibration (`setup()`)
1. Initializes the Motor Shield (`initMotorShield()`), QTR-RC line sensors and PID/PD structs (`initDriveLine()`), and launcher PWM, three servos, and QTR ball counter (`initRandom()`).
2. Runs an actuator self-check cycling `kaugummi` (`1030` → `1111 µs`), `hebel` (`500` → `1450 µs`), and the flywheel (`PWM 30` → `0`).
3. Executes `sensorKalibrieren()`: illuminates `LED_BUILTIN` and performs **200** `qtr.calibrate()` reads while the operator sweeps the robot across the black line and white floor, then waits **4 seconds** before entering `loop()`.

### 2. PID / PD Controllers
All line controllers regulate against the center position `maxposition / 2 = 2000` (on Pololu's `0–4000` black-line scale):

| Controller | File | Gains (`Kp`, `Ki`, `Kd`) | Role |
| :--- | :--- | :--- | :--- |
| `pid` | `02_DriveLine.ino` | `0.031`, `0.020`, `0.031` | Primary forward line-following loop (`defaultSpeed = 80`, anti-windup clamp `±3 × defaultSpeed`, 25 ms tick). |
| `pidSLOW` | `07_followingPID.ino` | `0.025`, `0.0035`, `0.003` | Slow forward alignment (`followingPID()`, base speed `35`) until all 5 sensors see white. |
| `pdBACK` | `07_followingPID.ino` | `-0.0018`, `—`, `0.011` | Reverse alignment (`followingPIDBACK()`, base speed `35`) until all 5 sensors see black. |
| `pdSHOOT` | `06_RandomFunctions.ino` | `0.00005`, `—`, `0.00005` | Optional closed-loop flywheel RPM controller (`shootingPD()`); competition run uses open-loop `shooting()`. |

### 3. Line-Pattern State Machine (`updateLineStatus()`)
Each QTR channel is binarized at threshold `> 555` (`1` = black, `0` = white). Transitions (`lineStatus != lineOldStatus`) trigger discrete robot behaviors:

| State | Sensor Pattern (`QTR_1` … `QTR_5`) | Behavior |
| :--- | :--- | :--- |
| `onLine` | Default (single/partial line under center) | Normal PID line tracking (`LED_BUILTIN` off). |
| `stop` | `1 1 1 1 1` (all black) | Delays `210 ms` to center, brakes, increments `adress` (`1..8`), and runs that station's shooting maneuver. |
| `station` | `1 _ _ _ 1` (outer black, ≥1 inner white) | Brakes, nudges alignment, deploys `hebel` (`500 µs` for 3 s, then `1000 µs`). |
| `shoot` | `0 1 1 1 0` (center three black) | Recognized track marker pattern (resets `LED_BUILTIN` via default handler). |
| `goal` | `0 0 0 0 0` (all white) | Lights `LED_BUILTIN`; halts both drive motors once held for **30 consecutive ticks** (~750 ms). |

### 4. Eight-Station Shooting Sequence (`adress` 1–8)
At every `stop` marker, the robot turns onto the shooting spur (`turnleft()` / `turnright()`), aligns with a 3-pass sequence (`followingPIDBACK()` → `followingPID()` → `followingPIDBACK()`), fires **5 balls** via `shooting(pwm, angle_us)` (monitored by `counting()` on `D2` with a 20 s safety timeout), drives off the spur (`Forward(55, 450)`), and turns back onto the main line:

| Station (`adress`) | Entry Turn | Flywheel PWM (`desiredspeed`) | Launch Angle (`winkel`) | Exit Turn | Notes |
| :---: | :---: | :---: | :---: | :---: | :--- |
| **1** | Left | `24` | `690 µs` | Right | Resets `hebel` to `1400 µs`; `2500 ms` settle delay after turn |
| **2** | Left | `24` | `685 µs` | Right | `2000 ms` settle delay after turn |
| **3** | Right | `30` | `1265 µs` | Left | `2000 ms` settle delay after turn |
| **4** | Right | `23.2` *(int `23`)* | `790 µs` | Left | — |
| **5** | Right | `21.5` *(int `21`)* | `750 µs` | Left | Resets `hebel` to `1400 µs` before turn |
| **6** | Left | `23.5` *(int `23`)* | `890 µs` | Right | — |
| **7** | Right | `30` | `1150 µs` | Left | — |
| **8** | Left | `24` | `685 µs` | Right | — |

---

## Dependencies & Installation

Third-party libraries are **not vendored** in this repository. Install them through the **Arduino IDE Library Manager** or **`arduino-cli`**.

### Required Libraries (Main Firmware & Tools)

| Library Manager Name | Tested Version | Author | Used By |
| :--- | :---: | :--- | :--- |
| `Adafruit Motor Shield V2 Library` | `1.1.3` | Adafruit | `firmware/IP24-Skript`, `tools/motor_shield_test`, `tools/flywheel_rpm_pid`, `tools/rpm_measurement`, `tools/shooter_serial_tuner` |
| `Adafruit BusIO` | `1.16.2` | Adafruit | Transitive I²C/SPI dependency of Adafruit drivers |
| `QTRSensors` | `4.0.0` | Pololu | `firmware/IP24-Skript`, `tools/qtr_line_debug`, `tools/qtr_ball_counter`, `tools/rpm_measurement`, `tools/shooter_serial_tuner` |
| `Servo` | `1.2.2` | Michael Margolis, Arduino | `firmware/IP24-Skript`, `tools/esc_calibration`, `tools/motor_shield_test`, `tools/servo_calibration`, `tools/rpm_measurement`, `tools/shooter_serial_tuner` |
| `Adafruit_VL53L0X` | `1.2.4` | Adafruit | `firmware/IP24-Skript`, `tools/laser_tof_test`, `tools/rpm_measurement` |

### Optional Libraries (`prototypes/imu_dead_reckoning` only)

| Library Manager Name | Tested Version | Author | Notes |
| :--- | :---: | :--- | :--- |
| `Adafruit L3GD20 U` | `2.0.3` | Adafruit | Sketch passes I²C address `0x69` explicitly — works with unmodified upstream library |
| `Adafruit LSM303 Accel` | `1.1.8` | Adafruit | Accelerometer driver |
| `Adafruit Unified Sensor` | `1.1.14` | Adafruit | Base sensor abstraction required by the IMU drivers |

### Quick Install with `arduino-cli`

```bash
# Install Arduino board cores
arduino-cli core install arduino:avr@1.8.6
arduino-cli core install arduino:renesas_uno@1.2.2

# Install main firmware & tool libraries
arduino-cli lib install \
  "Adafruit Motor Shield V2 Library@1.1.3" \
  "Adafruit BusIO@1.16.2" \
  "QTRSensors@4.0.0" \
  "Servo@1.2.2" \
  "Adafruit_VL53L0X@1.2.4"

# Optional: install IMU libraries for prototypes/imu_dead_reckoning
arduino-cli lib install \
  "Adafruit L3GD20 U@2.0.3" \
  "Adafruit LSM303 Accel@1.1.8" \
  "Adafruit Unified Sensor@1.1.14"
```

### Build Profiles (`firmware/IP24-Skript/sketch.yaml`)

`firmware/IP24-Skript/sketch.yaml` pins the exact cores and library versions for `arduino-cli` across three profiles:

- **`uno`** — Arduino Uno R3 (`arduino:avr:uno`)
- **`minima`** — Arduino Uno R4 Minima (`arduino:renesas_uno:minima`)
- **`unor4wifi`** — Arduino Uno R4 WiFi (`arduino:renesas_uno:unor4wifi`)

---

## Building & Verification

### Arduino IDE
1. Install the required libraries listed above via **Tools → Manage Libraries…**.
2. Open [`firmware/IP24-Skript/IP24-Skript.ino`](firmware/IP24-Skript/IP24-Skript.ino) — the IDE automatically loads all sibling `.ino` and `.h` tabs (`01_MotorShield.ino` through `07_followingPID.ino`).
3. Select **Arduino Uno** (or **Arduino UNO R4 Minima** / **Arduino UNO R4 WiFi**) and the target serial port, then click **Verify** or **Upload**.

### `arduino-cli`
Compile using a profile defined in `firmware/IP24-Skript/sketch.yaml` (automatically resolves pinned cores and libraries):

```bash
arduino-cli compile --profile uno firmware/IP24-Skript
arduino-cli compile --profile minima firmware/IP24-Skript
arduino-cli compile --profile unor4wifi firmware/IP24-Skript
```

Or compile against locally installed libraries by FQBN:

```bash
arduino-cli compile --fqbn arduino:avr:uno firmware/IP24-Skript
```

### Build Smoke Test (`scripts/verify_builds.sh`)
Run the repository build-verification script to compile `firmware/IP24-Skript` across all three Uno targets (`arduino:avr:uno`, `arduino:renesas_uno:minima`, `arduino:renesas_uno:unor4wifi`) plus every sketch in `tools/` and `prototypes/` on `arduino:avr:uno`:

```bash
# Uses arduino-cli on PATH (or bundled inside Arduino IDE.app on macOS)
./scripts/verify_builds.sh

# Point to a custom or offline Arduino libraries directory
./scripts/verify_builds.sh --libraries /path/to/arduino/libraries
```
