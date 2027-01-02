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

Other builds can share the machine, after the kernel or without one:

    bash scripts/aws/build-kernel.sh build -40 <output directory> <folder> "<arguments>"
    bash scripts/aws/build-kernel.sh jobs <folder> "<arguments>" [<folder> "<arguments>"]...

Such a folder has `run.sh` and the archives it needs (`*.tar.*`). `run.sh` runs as a normal user with `sudo`. It writes a line on
where it is to the file `state`, the last one being `... ended with CODE ...`, and packs what it made as `result.tar.*`. That and
`run.log` come back into the folder, also after a failure. A kernel is copied back before the first of them starts, and one that fails does not
stop the next. A folder whose files change during the upload is not run. Read a foreign `run.sh` before you run it.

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

A new account may be limited to 32 Spot cores in a region, which is one such machine. A second one then does not start.

AWS can take a Spot machine back during a build. Then start again.
