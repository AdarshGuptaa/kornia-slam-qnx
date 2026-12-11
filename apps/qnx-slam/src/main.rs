//! Monocular EuRoC replay on top of kornia-slam.
//!
//! This is the QNX port's harness, not a replacement for `kornia-slam-app`.
//! It loads one EuRoC cam0 stream, feeds the frames to `SlamSystem`, writes a
//! TUM trajectory, records per-frame latency, and optionally emits JSON
//! telemetry for the host-side Rerun bridge.

mod rt;
mod telemetry;

use std::fs::File;
use std::io::{BufRead, BufReader, BufWriter, Write};
use std::path::{Path, PathBuf};
use std::time::{Duration, Instant};

use anyhow::{Context, Result};
use argh::FromArgs;
use kornia_3d::camera::PinholeCamera;
use kornia_3d::pose::Pose3d;
use kornia_image::{Image, ImageSize};
use kornia_slam::system::FrontendConfig;
use kornia_slam::{SensorRig, SlamSystem, SystemConfig, TrackingStatus};
use serde::Deserialize;

#[derive(FromArgs)]
/// Replay a EuRoC cam0 sequence through kornia-slam and write a TUM trajectory.
struct Args {
    /// euroc sequence directory (contains mav0/cam0)
    #[argh(option)]
    data: String,

    /// first frame to process
    #[argh(option, default = "0")]
    start_frame: usize,

    /// number of frames to process; 0 = all
    #[argh(option, default = "0")]
    max_frames: usize,

    /// replay rate in Hz; 0 = unpaced
    #[argh(option, default = "30.0")]
    rate: f64,

    /// image scale factor and intrinsic scale (1.0 = native, 0.5 = half)
    #[argh(option, default = "1.0")]
    scale: f64,

    /// ORB keypoints per frame; lower is faster
    #[argh(option, default = "1000")]
    keypoints: usize,

    /// trajectory output in TUM format
    #[argh(option, default = "\"traj.txt\".to_string()")]
    trajectory_out: String,

    /// per-frame latency CSV
    #[argh(option, default = "\"latency.csv\".to_string()")]
    latency_out: String,

    /// emit newline-delimited json telemetry on stdout
    #[argh(switch)]
    telemetry: bool,

    /// include 2d keypoints in telemetry
    #[argh(switch)]
    telemetry_keypoints: bool,

    /// include map points in telemetry on keyframes
    #[argh(switch)]
    telemetry_map: bool,

    /// request sched_fifo for this process (QNX and Linux)
    #[argh(switch)]
    sched_fifo: bool,

    /// scheduling priority used with sched_fifo
    #[argh(option, default = "10")]
    priority: i32,
}

#[derive(Debug, Deserialize)]
struct SensorYaml {
    resolution: [usize; 2],
    intrinsics: [f64; 4],
    distortion_coefficients: [f64; 4],
}

struct Frame {
    timestamp_ns: u64,
    path: PathBuf,
}

fn load_euroc(data: &Path) -> Result<(PinholeCamera, ImageSize, Vec<Frame>)> {
    let cam = data.join("mav0").join("cam0");
    let sensor_path = cam.join("sensor.yaml");
    let sensor: SensorYaml = serde_yaml::from_reader(
        File::open(&sensor_path).with_context(|| format!("open {}", sensor_path.display()))?,
    )
    .with_context(|| format!("parse {}", sensor_path.display()))?;

    let [fx, fy, cx, cy] = sensor.intrinsics;
    let [k1, k2, p1, p2] = sensor.distortion_coefficients;
    let camera = PinholeCamera {
        fx,
        fy,
        cx,
        cy,
        k1,
        k2,
        p1,
        p2,
    };
    let [width, height] = sensor.resolution;
    let size = ImageSize { width, height };

    let csv_path = cam.join("data.csv");
    let file = File::open(&csv_path).with_context(|| format!("open {}", csv_path.display()))?;
    let mut frames = Vec::new();
    for line in BufReader::new(file).lines() {
        let line = line?;
        let line = line.trim();
        if line.is_empty() || line.starts_with('#') {
            continue;
        }
        let (stamp, name) = line
            .split_once(',')
            .with_context(|| format!("bad row in {}", csv_path.display()))?;
        frames.push(Frame {
            timestamp_ns: stamp.trim().parse().context("timestamp")?,
            path: cam.join("data").join(name.trim()),
        });
    }
    anyhow::ensure!(!frames.is_empty(), "no frames in {}", csv_path.display());
    Ok((camera, size, frames))
}

fn finite(pose: &Pose3d) -> bool {
    pose.rotation.is_finite()
        && pose.translation.x.is_finite()
        && pose.translation.y.is_finite()
        && pose.translation.z.is_finite()
}

fn write_pose(out: &mut impl Write, timestamp_ns: u64, pose_world_to_cam: &Pose3d) -> Result<()> {
    let world_from_cam = telemetry::camera_to_world(pose_world_to_cam);
    if !finite(&world_from_cam) {
        return Ok(());
    }
    let t = world_from_cam.translation;
    let [qx, qy, qz, qw] = telemetry::quat_xyzw(&world_from_cam);
    writeln!(
        out,
        "{timestamp_ns} {:.9} {:.9} {:.9} {qx:.9} {qy:.9} {qz:.9} {qw:.9}",
        t.x, t.y, t.z
    )?;
    Ok(())
}

fn percentile(sorted: &[f64], p: f64) -> f64 {
    if sorted.is_empty() {
        return 0.0;
    }
    let idx = ((sorted.len() - 1) as f64 * p).round() as usize;
    sorted[idx]
}

fn status_str(status: TrackingStatus) -> &'static str {
    match status {
        TrackingStatus::Tracked => "Tracked",
        TrackingStatus::KeyframeAccepted => "KeyframeAccepted",
        TrackingStatus::Skipped => "Skipped",
    }
}

fn main() -> Result<()> {
    let args: Args = argh::from_env();

    if args.sched_fifo {
        match rt::set_realtime_priority(args.priority) {
            Ok(()) => eprintln!("sched: SCHED_FIFO priority {}", args.priority),
            Err(err) => eprintln!("sched: SCHED_FIFO failed: {err}"),
        }
    }

    anyhow::ensure!(args.scale > 0.0, "--scale must be positive");
    let (mut camera, mut size, frames) = load_euroc(Path::new(&args.data))?;
    if (args.scale - 1.0).abs() > f64::EPSILON {
        camera.fx *= args.scale;
        camera.fy *= args.scale;
        camera.cx *= args.scale;
        camera.cy *= args.scale;
        size = ImageSize {
            width: (size.width as f64 * args.scale).round() as usize,
            height: (size.height as f64 * args.scale).round() as usize,
        };
    }
    let rig = (
        camera.fx,
        camera.fy,
        camera.cx,
        camera.cy,
        size.width,
        size.height,
    );

    let start = args.start_frame.min(frames.len());
    let end = if args.max_frames == 0 {
        frames.len()
    } else {
        (start + args.max_frames).min(frames.len())
    };
    let frames = &frames[start..end];
    anyhow::ensure!(!frames.is_empty(), "empty frame window");

    let mut config = SystemConfig::default();
    if let Some(orb) = config.pipeline.orb_mut() {
        match &mut orb.frontend {
            FrontendConfig::Orb(frontend) => frontend.n_keypoints = args.keypoints,
        }
    }
    let mut system = SlamSystem::build(config, SensorRig::mono(camera, size))?;

    let mut tel = if args.telemetry {
        let mut telemetry_out = telemetry::Telemetry::new(std::io::stdout());
        telemetry_out.send(&telemetry::Event::Rig {
            fx: rig.0,
            fy: rig.1,
            cx: rig.2,
            cy: rig.3,
            width: rig.4,
            height: rig.5,
        });
        Some(telemetry_out)
    } else {
        None
    };

    let mut traj = BufWriter::new(File::create(&args.trajectory_out)?);
    let mut latency = BufWriter::new(File::create(&args.latency_out)?);
    writeln!(latency, "frame,timestamp_ns,process_ms,status")?;

    let deadline_ms = if args.rate > 0.0 {
        1000.0 / args.rate
    } else {
        f64::INFINITY
    };
    let run_start = Instant::now();
    let mut times = Vec::with_capacity(frames.len());
    let mut misses = 0usize;
    let mut errors = 0usize;

    for (idx, frame) in frames.iter().enumerate() {
        if args.rate > 0.0 {
            let target = run_start + Duration::from_secs_f64(idx as f64 / args.rate);
            let now = Instant::now();
            if target > now {
                std::thread::sleep(target - now);
            }
        }

        let decoded = image::open(&frame.path)
            .with_context(|| format!("open {}", frame.path.display()))?
            .to_luma8();
        let img = if (args.scale - 1.0).abs() > f64::EPSILON {
            image::imageops::resize(
                &decoded,
                size.width as u32,
                size.height as u32,
                image::imageops::FilterType::Triangle,
            )
        } else {
            decoded
        };
        let image = Image::<u8, 1>::from_size_slice(
            ImageSize {
                width: img.width() as usize,
                height: img.height() as usize,
            },
            img.as_raw(),
        )?;

        let t0 = Instant::now();
        let result = system.process_image(frame.timestamp_ns as f64 * 1e-9, &image);
        let ms = t0.elapsed().as_secs_f64() * 1000.0;
        times.push(ms);
        if ms > deadline_ms {
            misses += 1;
        }

        match result {
            Ok(result) => {
                if result.status != TrackingStatus::Skipped {
                    write_pose(&mut traj, frame.timestamp_ns, &result.pose_world_to_cam)?;
                }

                let world = telemetry::camera_to_world(&result.pose_world_to_cam);
                if let Some(t) = tel.as_mut() {
                    if finite(&world) {
                        t.send(&telemetry::Event::Frame {
                            i: start + idx,
                            ts: frame.timestamp_ns,
                            p: [
                                world.translation.x,
                                world.translation.y,
                                world.translation.z,
                            ],
                            q: telemetry::quat_xyzw(&world),
                            ms,
                            status: status_str(result.status),
                            kf: system.current_keyframe_idx().unwrap_or(start + idx),
                        });
                    }
                    if args.telemetry_keypoints {
                        let keypoints = system.frontend_observation().keypoints_xy.clone();
                        t.send(&telemetry::Event::Keypoints {
                            i: start + idx,
                            xy: &keypoints,
                        });
                    }
                    if args.telemetry_map && result.status == TrackingStatus::KeyframeAccepted {
                        let mut pts = Vec::new();
                        system.with_map_points(|map| {
                            pts.extend(map.iter().filter(|p| !p.culled).take(5000).map(|p| {
                                [
                                    p.position.x as f32,
                                    p.position.y as f32,
                                    p.position.z as f32,
                                ]
                            }));
                        });
                        t.send(&telemetry::Event::Map {
                            i: start + idx,
                            pts,
                        });
                    }
                }

                writeln!(
                    latency,
                    "{},{},{:.3},{:?}",
                    start + idx,
                    frame.timestamp_ns,
                    ms,
                    result.status
                )?;
            }
            Err(err) => {
                errors += 1;
                writeln!(
                    latency,
                    "{},{},{:.3},error",
                    start + idx,
                    frame.timestamp_ns,
                    ms
                )?;
                eprintln!("frame {}: {err}", start + idx);
            }
        }
    }

    traj.flush()?;
    latency.flush()?;

    times.sort_by(|a, b| a.partial_cmp(b).unwrap());
    let n = times.len();
    let p50 = percentile(&times, 0.50);
    let p95 = percentile(&times, 0.95);
    let p99 = percentile(&times, 0.99);
    let max = times.last().copied().unwrap_or(0.0);
    let summary = format!(
        "frames={n} errors={errors} deadline_ms={deadline_ms:.1} misses={misses} \
         p50={p50:.1}ms p95={p95:.1}ms p99={p99:.1}ms max={max:.1}ms"
    );

    if let Some(t) = tel.as_mut() {
        t.send(&telemetry::Event::Summary {
            frames: n,
            errors,
            misses,
            p50,
            p95,
            p99,
            max,
        });
        eprintln!("{summary}");
    } else {
        println!("{summary}");
    }

    Ok(())
}
