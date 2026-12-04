 ﷽

# Infijar - Offensive Security container image

This project contains a containerfile to build a custom container that is ready
to go for pentesting/training. It is an opinionated setup with the tools that I
primarily use.

The magic is in the Ansible collection though, and not really here.

See the collection here: <https://github.com/AhmedAA/infijar-ansible>

There is a ready to go image here: `sudo podman pull ghcr.io/ahmedaa/infijar:full`

## Building container

Podman:

```shell
sudo podman build --build-arg "NETSEC=true" --build-arg "APPSEC=true" --build-arg "BURP_COMMUNITY=true" --build-arg "BURP_PRO=false" -t infijar -f Containerfile .
```

Desktop is included by default (`DESKTOP=true`). Pass `--build-arg "DESKTOP=false"` to build without it:

```shell
sudo podman build --build-arg "DESKTOP=false" -t infijar -f Containerfile .
```

Docker (poor you):

```shell
docker build --build-arg "NETSEC=true" --build-arg "APPSEC=true" --build-arg "BURP_COMMUNITY=true" --build-arg "BURP_PRO=false" -t infijar -f Containerfile .
```

## Running containers

**First of all, this is not a VM. You do not get the same level of isolation and
other benefits that a VM provides, if you need that, then please use a VM.**

You will the need following capabilities added to the container, depending on what you are using it for, you can pick and choose when starting it.

- NET_ADMIN - Allows you to set up a VPN tunnel, and generally modify network interfaces.
- NET_RAW - Allows you to perform raw packet socket creation, which is needed by
  for example nmap and responder.
- NET_BROADCAST - Allows you to broadcast network requests.
- SYS_PTRACE - Needed if you use debuggers, such as gdb.
- SYS_ADMIN - Allows for mounting filesystems, managing namespaces, and sysadmin
  tasks.
- SYS_RAWIO - Allows to access raw IO ports (i.e., access to hardware).

I recommend you the capabilities you need to the specific container you start.
If you do not know what you might need, then feel free to add them all, but just
know that it is typically not good practice.

## Installing individual tools without rebuilding

The image ships without the collection but keeps `ansible-core`, `python3-apt`
and `git`, so `infijar-install` can add tools to a running container:

```shell
infijar-install nmap
```

It clones the collection to a temp dir under `/tmp`, runs the collection's
`playbooks/install_tools.yml` against localhost and removes the clone
afterwards. Only the requested tools are installed; the common role, the
cleanup tasks and post_install are never run. Pass several tools at once:

```shell
infijar-install nmap masscan
```

By default it installs the collection commit the image was built from, which
is recorded in `/etc/infijar/install.conf` at build time:

```shell
repo=https://github.com/AhmedAA/infijar-ansible.git
ref=<commit of the collection the image was built from>
```

Override the ref per run with `--ref REF` or track the default branch tip with
`--latest` (repeat installs of the same ref reuse a cached clone under
`/tmp/infijar-cache`):

```shell
infijar-install --list                 # print the tools the collection supports
infijar-install --latest nmap          # use the default branch tip
```

`--repo URL` clones the collection from another git repo instead of the
configured one. `--keep-sources` keeps the clone and prints its location
for inspection. With no repo configured anywhere (no flag, environment
variable or config file), the CLI falls back to the upstream default
`https://github.com/AhmedAA/infijar-ansible.git`.

`INFIJAR_REPO` and `INFIJAR_REF` override the config file without flags.
`ansible-core` is intentionally kept in the image for this command; see
`infijar-install --help` for all options.

## Run with VNC and VPN capabilities

```shell
sudo podman run -it \
  --net=host \
  --cap-add=NET_ADMIN \
  --cap-add=NET_RAW \
  --cap-add=SYS_PTRACE \
  --cap-add=SYS_ADMIN \
  --device /dev/net/tun:/dev/net/tun \
  -v /path/to/your/config.ovpn:/root/my-vpn.ovpn:z \
  -e VNC_PASSWORD=your-secret-password \
  ghcr.io/ahmedaa/infijar:full

start-desktop
```

From within the container, run `start-desktop` and connect to VNC.

If you want to run it **without** the `--net=host` flag, then you can start a
noVNC instance, that you can access through your browser:

```shell
sudo podman run -it \
  --cap-add=NET_ADMIN \
  --cap-add=NET_RAW \
  --cap-add=SYS_PTRACE \
  --cap-add=SYS_ADMIN \
  --device /dev/net/tun:/dev/net/tun \
  -v /path/to/your/config.ovpn:/root/my-vpn.ovpn:z \
  -e VNC_PASSWORD=your-secret-password \
  -e VNC_PROTO=http \
  -e VNC_PORT=6901 \
  -e VNC_BIND_HOST=0.0.0.0 \
  -p 6901:6901 \
  ghcr.io/ahmedaa/infijar:full

start-desktop
```

## Run with X forwarding

If you do not want to run a full desktop, but still want GUI apps.

```shell
xhost +local:root

sudo podman run -it --rm \
  --net=host \
  --cap-add=NET_ADMIN \
  --cap-add=NET_RAW \
  --cap-add=SYS_PTRACE \
  --cap-add=SYS_ADMIN \
  --env DISPLAY=$DISPLAY \
  --volume /tmp/.X11-unix:/tmp/.X11-unix \
  --security-opt label=disable \
  infijar:latest
```

## Run when developing

```shell
sudo podman run -d --name infijar-dev -v <PATH/TO/ANSIBLE/COLLECTION/ROOT>:/root/.ansible/collections/ansible_collections/offensive_security/tools:z -v <PATH/TO/CONTAINER/BUILD/FOLDER>:/builder:z --network=host infijar-dev

sudo podman exec infijar-dev ansible-playbook /builder/playbook.yml -e "container=true" -e "desktop=true" -e "build_appsec=true"
```

## How I run it

**Without desktop:**

```shell
xhost +local:root

sudo podman run -it --name infijar-htb \
   --hostname infijar \
   --cap-add=NET_RAW \
   --cap-add=NET_ADMIN \
   --cap-add=SYS_PTRACE \
   --cap-add=SYS_ADMIN \
   --device /dev/net/tun:/dev/net/tun \
   -e DISPLAY=$DISPLAY \
   -v /tmp/.X11-unix:/tmp/.X11-unix \
   -v $(pwd):/workspace \
   --workdir /workspace \
   --security-opt label=disable \
   ghcr.io/ahmedaa/infijar:full
```

**With desktop:**

```shell
sudo podman run -it --name infijar-htb \
   --network host \
   --cap-add=NET_RAW \
   --cap-add=NET_ADMIN \
   --cap-add=SYS_PTRACE \
   --cap-add=SYS_ADMIN \
   --device /dev/net/tun:/dev/net/tun \
   -e DISPLAY=$DISPLAY \
   -v /tmp/.X11-unix:/tmp/.X11-unix \
   -v $(pwd):/workspace \
   --workdir /workspace \
   --security-opt label=disable \
   ghcr.io/ahmedaa/infijar:full

start-desktop
```