# Run a shell session somewhere else

Connects a `bash` or `zsh` session to another computer or a container,
so the chunks that use the session run there. All else about them stays
the same: what one chunk sets up is there for the next, each command's
output follows its code, and R can read and set the shell's variables.

## Usage

``` r
bash_connect(command, session = "default", timeout = 60)

zsh_connect(command, session = "default", timeout = 60)
```

## Arguments

- command:

  The command that starts the shell there, as a character vector: the
  program, then its arguments, the last of which is `bash` or `zsh`, or
  the path of one. `NULL` brings the session back to this computer.

- session:

  Session name. Each name is a separate shell process, and sessions of
  different shells are separate even when they share a name.

- timeout:

  Seconds to wait for the shell to answer.

## Value

`NULL`, invisibly.

## Details

`command` is what you would type in a terminal to start a bash there,
one word to a string, without an option that asks for a terminal (`-t`):

- `c("ssh", "me@cluster", "bash")`

- `c("docker", "run", "-i", "--rm", "debian", "bash")`, for a new
  container that's gone when the session ends. `-i` has to be there.

- `c("docker", "exec", "-i", "my-container", "bash")`, for one that
  runs.

Other programs that start a bash somewhere and pass its input and output
along, such as `podman`, `kubectl` or `singularity`, should do as well,
but haven't been tried.

There, conch needs only bash or zsh, a folder for temporary files, and
the programs that every Linux and macOS has (such as `cat` and `od`).
`docker run` downloads an image that isn't there yet, which can take
longer than `timeout`, so pull a big one first.

Call it in a hidden setup chunk (`include: false`), which keeps the
names of hosts and images out of the document. conch leaves them out of
its errors too: what `ssh` or `docker` itself says about a problem goes
to the console. If the session is running already, it starts over.

The session starts in the folder that the command starts in, such as
your home folder there, with that place's environment variables. It
doesn't see the document's folder, unless you see to that, as with
docker's `-v`.

## Passwords

conch can't pass on a question. For `ssh`, it turns on `BatchMode`, so
that a connection that needs a password, or has a host key that's new,
fails right away. Connect once in a terminal to accept the host key, and
use a key, with `ssh-agent` if it has a passphrase. Where it takes a
password or a code every time, set up `ControlMaster` and `ControlPath`
in your `~/.ssh/config` and keep a connection open in a terminal, which
conch's then goes through.

## When the connection ends

If it's lost, the chunk that was running, or else the next one, stops
the render with an error, as after a timeout. For `ssh`, conch turns on
`ServerAliveInterval`, to find out within a minute. With `error: true`
the render goes on, and the chunk after that connects again, to a new
shell. A session never falls back to this computer.

As soon as the other side notices that the connection is gone, it ends
the session and what it runs, and deletes conch's files. What a chunk
detached on purpose, such as a job for a cluster's queue or a program
started with `setsid`, goes on. If this computer drops off the network
without a word, it depends on the server's settings when it notices.

## Examples

``` r
if (FALSE) { # \dontrun{
bash_connect(c("docker", "run", "-i", "--rm", "debian", "bash"))
bash_run("cat /etc/os-release")
bash_connect(c("ssh", "me@cluster", "bash"), session = "cluster")
bash_run("hostname", session = "cluster")
} # }
```
