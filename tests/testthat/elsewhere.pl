# Stands in for ssh and docker in the tests: starts a command as they would,
# with another home and temporary folder, few environment variables, and pipes
# of its own to it, so that it only learns that this program is gone from the
# end of its input, as over a network.
#
#   perl elsewhere.pl ssh [-o OPTION]... HOST WORD...
#   perl elsewhere.pl docker run|exec [-i] [--rm] IMAGE WORD...
#
# These environment variables change what it does:
#   ELSEWHERE_DIR     the folder for the other side's home/ and tmp/. When a
#                     file named "drop" shows up in it, the connection breaks.
#   ELSEWHERE_LOCAL   paths of this side, separated by newlines. It stops when
#                     one of them comes in, or the document's code would work
#                     here only because both sides are the same computer.
#   ELSEWHERE_DELAY   seconds to hold up everything that goes through.
#   ELSEWHERE_BANNER  a login message, on the other side's stdout and on stderr.
#   ELSEWHERE_PATH    the other side's PATH, if not /usr/bin:/bin.
#   ELSEWHERE_ASKS    asks for a password, and waits for it.
use strict;
use warnings;
use POSIX ();

my $kind = shift @ARGV;
my $dir = $ENV{ELSEWHERE_DIR};
my @local = split /\n/, $ENV{ELSEWHERE_LOCAL} // "";
my $delay = $ENV{ELSEWHERE_DELAY} || 0;
my $banner = $ENV{ELSEWHERE_BANNER} // "";
my $asks = $ENV{ELSEWHERE_ASKS};
$| = 1;
binmode $_ for *STDIN, *STDOUT, *STDERR;

my ($options, @command) = ("");
if ($kind eq "docker") {
  shift @ARGV;
}
while (@ARGV && $ARGV[0] =~ /^-/) {
  $options .= " " . shift @ARGV;
  $options .= " " . shift @ARGV if $options =~ / -o$/;
}
my $host = shift @ARGV;
if ($kind eq "ssh") {
  # sshd hands the words, pasted together, to the user's shell
  @command = ("/bin/sh", "-c", ($banner ne "" ? "echo '$banner'; " : "") . join(" ", @ARGV));
} else {
  @command = @ARGV;
}

print STDERR "** $banner ($host)\n" if $banner ne "";
if ($asks) {
  if ($options =~ /BatchMode=yes/) {
    print STDERR "me\@$host: Permission denied (publickey,password).\n";
    exit 255;
  }
  print STDERR "me\@$host\'s password: ";
  sleep 3600;
}

pipe(my $in_r, my $in_w) or die;
pipe(my $out_r, my $out_w) or die;
pipe(my $err_r, my $err_w) or die;
my $pid = fork() // die;
if (!$pid) {
  POSIX::setsid();
  POSIX::dup2(fileno($in_r), 0);
  POSIX::dup2(fileno($out_w), 1);
  POSIX::dup2(fileno($err_w), 2);
  POSIX::close($_) for 3 .. 63;
  open(STDIN, "<", "/dev/null") if $kind eq "docker" && $options !~ / -i/;
  %ENV = (HOME => "$dir/home", TMPDIR => "$dir/tmp", TMPPREFIX => "$dir/tmp/zsh", PATH => $ENV{ELSEWHERE_PATH} || "/usr/bin:/bin", ELSEWHERE => $kind);
  chdir "$dir/home";
  { no warnings; exec { $command[0] } @command; }
  print STDERR "$command[0]: not found\n";
  POSIX::_exit(127);
}
close $_ for $in_r, $out_w, $err_w;

my $seen = "";
my %from = (fileno(STDIN) => [*STDIN, $in_w], fileno($out_r) => [$out_r, *STDOUT], fileno($err_r) => [$err_r, *STDERR]);
$SIG{PIPE} = "IGNORE";
while ($from{fileno $out_r} || $from{fileno $err_r}) {
  if (-e "$dir/drop") {
    unlink "$dir/drop";
    print STDERR "Connection to $host closed by remote host.\n";
    exit 255;
  }
  my $bits = "";
  vec($bits, $_, 1) = 1 for keys %from;
  next unless select($bits, undef, undef, 0.05) > 0;
  for my $fd (keys %from) {
    next unless vec($bits, $fd, 1);
    my ($in, $out) = @{ $from{$fd} };
    my $n = sysread($in, my $text, 65536);
    if ($n && $fd == fileno(STDIN)) {
      $seen = substr($seen, -4096) . $text;
      for my $path (@local) {
        if (index($seen, $path) >= 0) {
          print STDERR "conch sent a path of this computer: $path\n";
          exit 99;
        }
      }
    }
    select(undef, undef, undef, $delay) if $delay;
    while ($n) {
      my $done = syswrite($out, $text) // last;
      $text = substr($text, $done);
      last if $text eq "";
    }
    if (!$n) {
      delete $from{$fd};
      close $out if $fd == fileno(STDIN);
    }
  }
}
waitpid($pid, 0);
exit($? & 127 ? 255 : $? >> 8);
