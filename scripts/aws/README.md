# Building on AWS

`build-kernel.sh` rents one arm64 Spot machine, builds the kernel on it, copies the package back and deletes the
machine. It needs the AWS command line, signed in, and a network that lets SSH
through on port 22 or 443; the script picks the one that works (`SSH_PORT` overrides it). It works in Git Bash and on Linux.

    bash scripts/aws/build-kernel.sh build -40 <output directory>

The output directory gets `result/` (the kernel package, its configuration, the list of patches and `SHA256SUMS`), the
build log and the memory use. The patches, the device tree and the scripts come from this checkout, also when they are not
committed yet. Nothing else is copied to the machine.

`MESA=1 bash scripts/aws/build-kernel.sh build ...` also builds [Mesa](../linux/build-mesa-glymur.sh) there, after the kernel.
If Mesa fails, the log says `MESA FAILED` and the kernel is still copied back.

The machine accepts SSH from your address only, with keys made for that one run.

It needs the configuration of Ubuntu's `7.0.0-30` kernel. If that is not installed here, give a copy with
`UBUNTU_CONFIG=<file>`.

## What it costs, and what limits it

Kernel `-40`, on 2027-01-01: 13 minutes from start to finish, 9 of them compiling, $0.09, and at most 9.8 GB of memory. `-41`, over port 443: the same.
`-42` with Mesa: 15 minutes, $0.10, 10.4 GB. `-43`, and after it the kernel of the macOS port: 20 minutes, $0.13.

- It asks only for Spot machines with 32 cores: first one with 128 GB, then one with 64 GB. It never falls back to the
  normal price.
- `MAX_PRICE` (default `0.60`) is the highest price an hour, in dollars. `MAX_MINUTES` (default `90`) is the longest run.
- The machine and its disk are deleted at the end, also after an error. Two timers on the machine delete it after
  `MAX_MINUTES` even if this computer goes away.
- Afterwards the script looks for leftovers and says so if it finds any. To look or clean up yourself:

        bash scripts/aws/build-kernel.sh check
        bash scripts/aws/build-kernel.sh purge

`REGION` and `TARGETS` choose another place or machine type.

AWS can take a Spot machine back during a build. Then start again.
