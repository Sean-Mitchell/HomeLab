
**After looking back, the firmware updates may have gone through and I didn't manually need to install them from Asus. There's currently a dashboard bug that sticks the nvidia july update for some reason ¯\\_(ツ)_/¯**


# Fix error with updates
download firmware package from 
https://www.asus.com/us/networking-iot-servers/desktop-ai-supercomputer/ultra-small-ai-supercomputers/asus-ascent-gx10/helpdesk_bios?model2Name=ASUS-Ascent-GX10
Follow the instructions for updating via terminal for offline user
https://www.asus.com/support/faq/1056213/#:~:text=Update%20with%20commands%20in%20Terminal%20(For%20offline%20user)

I had to manually install the `apt install nvidia-firmware-580.580.159.03` package per https://forums.developer.nvidia.com/t/dgx-spark-july-2026-software-update-issue/376981/17

# Setting Up 2x DGX spark NCCL tests 
1: requires following this & using the users set up in this step: https://build.nvidia.com/spark/connect-two-sparks/stacked-sparks
    - This will not work if you use this on your main user as SSH isn't set up between the two, even though connectivity is
There's an issue due to a hardcoded version in nvidia's page here: https://build.nvidia.com/spark/nccl/stacked-sparks
In step 2 when running `git clone -b v2.30.7-1 https://github.com/NVIDIA/nccl.git ~/nccl/`, it turns out that that version is missing functionality required by the ~/nccl-tests/ repo which is build in step 3
user w/e the most up to date version is (v2.32.3-1 at time of writing)
`git clone -b v2.32.3-1 https://github.com/NVIDIA/nccl.git ~/nccl/`

There's now an error with the nccl-tests repo because `-lmp_cxx` isn't added to the makefile
`NVLDFLAGS += -L$(MPI_HOME)/lib -L$(MPI_HOME)/lib64 -lmpi -lmpi_cxx`
so you need to do that, and then it'll compile per: https://forums.developer.nvidia.com/t/2x-gb10-nccl-tests-wont-build/381746/2

Requires:
# Set network interface environment variables (use your management network interface)
export CUDA_HOME="/usr/local/cuda"
export MPI_HOME="/usr/lib/aarch64-linux-gnu/openmpi"
export NCCL_HOME="$HOME/nccl/build/"
export LD_LIBRARY_PATH="$NCCL_HOME/lib:$CUDA_HOME/lib64/:$MPI_HOME/lib:$LD_LIBRARY_PATH"
export UCX_NET_DEVICES=enP7s7
export NCCL_SOCKET_IFNAME=enP7s7
export OMPI_MCA_btl_tcp_if_include=enP7s7

mpirun -np 2 -H 192.168.5.32:1,192.168.5.27:1 \
  --mca plm_rsh_agent "ssh -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no" \
  -x LD_LIBRARY_PATH=$LD_LIBRARY_PATH \
  $HOME/nccl-tests/build/all_gather_perf -b 16G -e 16G -f 2

mpirun -np 2 -H 192.168.5.27:1,192.168.5.32:1 \
  --mca plm_rsh_agent "ssh -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no" \
  -x LD_LIBRARY_PATH=$LD_LIBRARY_PATH \
  $HOME/nccl-tests/build/all_gather_perf

mpirun -np 2 -H gx10-b8c3:1,gx10-0fa5:1 hostname


# DeepSeek 1214 Sessions Cache - Cap It So It Doesn't Fill the Disk

## What's being changed
1. The TensorFold session cache is what caused the overnight lockup. It's a prompt/KV cache under `~/.cache/dsv41-tensorfold/sessions-DeepSeek-V4.1-Flash-1214-EXL3-v3-2.9bpw/` (mounted into the containers as `/sessions`) so multi-turn chats and agent loops can resume instead of re-prefilling from 0.
1. It is not conversation history and not needed for the server to work. Deleting it loses nothing but the first-token speedup.
1. The old `local.sh` had no disk cap set, so the engine used its built-in default of `SESSION_DISK_GIB=64`, and that number is **per Spark** - so up to 64GiB on the head + 64GiB on the worker.
1. On the 1TB drives (around 100GB free on the head after clearing out the HF cache) that eats most of the remaining space, and once the root filesystem is full SSH, systemd and everything else stop working. That's the lockup.
1. Also note the "64 GiB NVMe" line in the recipe README is misleading: `TF_DSV41_SESSION_DISK_GIB` is a soft LRU budget, not a mount or a filesystem quota, and nothing in the recipe checks free disk space before writing.

## Why cap it instead of turning it off
1. `SESSIONS=0` works but every turn of a long agent loop re-prefills the whole prompt. At ~3000 tok/s prefill a 32K turn is another ~10s, a 100K turn ~30s, on every turn.
1. With `SESSIONS=1` the loop resumes from the cached prefix and only pays the new tokens.
1. Also `SESSION_RESIDENT_GIB` is not the disk cap - it limits idle session state kept in RAM in the KV pool. The pool is only ~2.62GiB per rank, so `SESSION_RESIDENT_GIB=64` does nothing. The disk knob is `SESSION_DISK_GIB`.

## Steps
1. Stop the stack on the head Spark (don't delete while it's running, the dir is locked).
    - `./stop.sh`
1. Check free space on both Sparks before picking a number.
    - `df -h /`
    - `ssh USER@192.168.21.12 'df -h /'`
1. See how much the cache is actually using.
    - `du -sh ~/.cache/dsv41-tensorfold/sessions-*/*/rank*`
    - `ls ~/.cache/dsv41-tensorfold/sessions-DeepSeek-V4.1-Flash-1214-EXL3-v3-2.9bpw/`
1. Delete the existing cache on both Sparks. Remove the whole sessions dir - don't delete individual `.tfs` files, snapshot files reference each other and a missing base file will stop the engine from booting during the reconcile scan.
    - `rm -rf ~/.cache/dsv41-tensorfold/sessions-DeepSeek-V4.1-Flash-1214-EXL3-v3-2.9bpw`
    - `ssh USER@192.168.21.12 'rm -rf ~/.cache/dsv41-tensorfold/sessions-DeepSeek-V4.1-Flash-1214-EXL3-v3-2.9bpw'`
1. Add the cap to `scripts/local.sh` in the sessions block. Aim for about 30-40% of the tightest Spark's free space.
    - `SESSION_DISK_GIB=32`
    - This is per Spark, so 32 here means up to 64GiB total across the pair.
    - A 100K token snapshot is roughly 175MB. The pinned build writes a full snapshot per turn (not a delta), so 32GiB holds ~180 snapshots.
    - Leave `SESSION_RESIDENT_GIB` unset or delete it, it does nothing at 64.
1. Start the stack again.
    - `./start.sh`
1. Validate the cache is being created and capped.
    - `du -sh ~/.cache/dsv41-tensorfold/sessions-*/*/rank*`
    - `df -h /`
    - Expect the sessions dir to grow toward the cap and then hover there as old entries get evicted LRU-style.

## If it fills up again
1. The usual symptom is `ssh` hanging and `docker` commands failing on both Sparks.
1. From the console, clear the cache and the cap is already in `local.sh` so it won't come back.
    - `rm -rf ~/.cache/dsv41-tensorfold/sessions-DeepSeek-V4.1-Flash-1214-EXL3-v3-2.9bpw`
1. If you can't SSH in at all, boot the VM to a root shell (single user / recovery mode) and run the same delete, then reboot.
1. The worker's cache is on the worker's own disk, so clear both if the worker was the one that filled.