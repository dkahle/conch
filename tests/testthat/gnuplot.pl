# A stand-in for gnuplot, for a computer where Octave can't draw. It answers
# what Octave asks, and makes each figure a blue line across a page of the size
# that Octave wants. Octave's own print() does the rest. Like macOS's OpenGL, it
# also says something on stderr that a document shouldn't show.
use strict;
if (@ARGV && $ARGV[0] eq '--version') { print "gnuplot 5.4 patchlevel 8\n"; exit }
my ($answers, $file, $kind, $w, $h);
while (<STDIN>) {
  if (/^set print "(.+?)"/) { open $answers, '>', $1 or die }
  elsif (/^set print;/) { close $answers }
  elsif (/print GPVAL_TERMINALS/) { print $answers "postscript svg\n" }
  elsif (/^if \(exists/) { print $answers "NaN\n" }
  ($kind, $w, $h) = ($1, $2, $3) if /^set terminal (\w+).* size ([\d.]+),([\d.]+)/;
  $file = $1 if /^set output '(.+?)'/;
}
exit unless $file;
print STDERR "FALLBACK (log once): Fallback to SW vertex for line stipple\n";
open my $out, '>', $file or die;
if ($kind eq 'svg') {
  print $out qq{<svg xmlns="http://www.w3.org/2000/svg" width="$w" height="$h"></svg>\n};
} else {
  ($w, $h) = ($w * 72, $h * 72);
  print $out "%!PS-Adobe-2.0 EPSF-2.0\n%%BoundingBox: 0 0 $w $h\n%%EndComments\n",
    "0 0 1 setrgbcolor 0 0 moveto $w $h lineto stroke showpage\n%%EOF\n";
}
