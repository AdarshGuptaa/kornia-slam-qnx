# AC-powered QEMU 7.2.22 upstream baseline

Two full 2,912-frame EuRoC V1_01_easy passes of unchanged upstream 489168a. First run followed guest reboot, second was warm; host cache was uncontrolled. Scale 0.5, 400 keypoints, source timestamps (20 Hz), FIFO 10, mlockall acknowledged, telemetry off. Sampled AC power remained online during both runs.

| Run | Misses | Median work ms | p95 work ms | Poses | SE3 ATE RMSE m |
| --- | ---: | ---: | ---: | ---: | ---: |
| First after reboot | 2836 | 81.1 | 109.0 | 2749 | 1.4983 |
| Warm | 2816 | 88.3 | 117.1 | 2802 | 1.3968 |

Actual emulator arguments/affinity and package identities are retained in virtualization.json and qemu-packages.json. This uses isolated Debian QEMU 7.2.22 with Ubuntu host libraries, four vCPUs, 2 GiB RAM, CPU set 4-11, KVM inside WSL2/Windows, IDE data disk 1280 MiB. Windows Balanced was unchanged. Five-second power samples are evidence of observed AC state, not an absolute continuous guarantee.

Accuracy was evaluated after timing using the unchanged upstream evaluator with evo 1.38.1 and numpy 2.5.5, RPE intervals 1 and 10. verified-comparison.json retains metrics and hashes. Faster observed timing than earlier battery/QEMU 8.2 runs does not isolate either cause. Feature-mode validation is handed off in docs/teammate-validation.md. The owned VM and temporary sleep-prevention monitor were stopped when the user requested pushing the branch.
