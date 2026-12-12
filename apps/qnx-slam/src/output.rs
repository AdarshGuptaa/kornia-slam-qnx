//! Inline evidence writer. Trajectory and latency rows are flushed before the
//! run is considered complete.
use anyhow::{Context, Result};
use std::fs::File;
use std::io::{BufWriter, Write};

pub struct Record {
    pub frame: usize,
    pub timestamp_ns: u64,
    pub scheduled_ms: f64,
    pub decode_ms: f64,
    pub process_ms: f64,
    pub work_ms: f64,
    pub lateness_ms: f64,
    pub status: &'static str,
    pub preparation_ms: f64,
    pub input_wait_ms: f64,
    pub input_underrun: bool,
    pub pose: Option<[f64; 7]>,
}

pub struct Files {
    traj: BufWriter<File>,
    latency: BufWriter<File>,
}

impl Files {
    pub fn open(trajectory: &str, latency: &str) -> Result<Self> {
        let traj = BufWriter::new(File::create(trajectory).context("create trajectory")?);
        let mut latency = BufWriter::new(File::create(latency).context("create latency CSV")?);
        writeln!(
            latency,
            "frame,timestamp_ns,scheduled_ms,decode_ms,process_ms,work_ms,lateness_ms,status,preparation_ms,input_wait_ms,input_underrun"
        )?;
        Ok(Self { traj, latency })
    }
    pub fn write(&mut self, r: Record) -> Result<()> {
        if let Some([x, y, z, qx, qy, qz, qw]) = r.pose {
            writeln!(
                self.traj,
                "{} {x:.9} {y:.9} {z:.9} {qx:.9} {qy:.9} {qz:.9} {qw:.9}",
                r.timestamp_ns
            )?;
        }
        writeln!(
            self.latency,
            "{},{},{:.3},{:.3},{:.3},{:.3},{:.3},{},{:.3},{:.3},{}",
            r.frame,
            r.timestamp_ns,
            r.scheduled_ms,
            r.decode_ms,
            r.process_ms,
            r.work_ms,
            r.lateness_ms,
            r.status,
            r.preparation_ms,
            r.input_wait_ms,
            r.input_underrun
        )?;
        Ok(())
    }
    pub fn finish(mut self) -> Result<()> {
        self.traj.flush().context("flush trajectory")?;
        self.latency.flush().context("flush timing CSV")
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn finish_drains_every_pose_and_timing_row() {
        let root = std::env::temp_dir().join(format!("qnx-output-{}", std::process::id()));
        std::fs::create_dir_all(&root).unwrap();
        let trajectory = root.join("trajectory.txt");
        let latency = root.join("latency.csv");
        let mut files = Files::open(trajectory.to_str().unwrap(), latency.to_str().unwrap()).unwrap();
        for frame in 0..3 {
            files
                .write(Record {
                    frame,
                    timestamp_ns: frame as u64,
                    scheduled_ms: frame as f64 * 50.0,
                    decode_ms: 2.0,
                    process_ms: 10.0,
                    work_ms: 11.0,
                    lateness_ms: 11.0,
                    status: "Tracked",
                    preparation_ms: 3.0,
                    input_wait_ms: 0.0,
                    input_underrun: false,
                    pose: Some([0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0]),
                })
                .unwrap();
        }
        files.finish().unwrap();
        assert_eq!(
            std::fs::read_to_string(&trajectory)
                .unwrap()
                .lines()
                .count(),
            3
        );
        let csv = std::fs::read_to_string(&latency).unwrap();
        assert_eq!(csv.lines().count(), 4);
        assert!(csv.lines().last().unwrap().starts_with("2,2,100.000,"));
        std::fs::remove_file(trajectory).unwrap();
        std::fs::remove_file(latency).unwrap();
        std::fs::remove_dir(root).unwrap();
    }
}
