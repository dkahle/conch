function conch_start()
%CONCH_START  Set up an Octave session for conch.
%   conch starts Octave with these environment variables, and sends it one
%   line that puts the first folder on the path and calls this function:
%
%     CONCH_OCTAVE     this folder, which holds conch_run
%     CONCH_FUNCTIONS  a folder of the session's own, for the classes that
%                      chunks define

addpath(getenv('CONCH_FUNCTIONS'));
% (so that output comes in order with what warnings and other programs print)
page_output_immediately(true);
% The qt toolkit can draw a figure that has no window, and so can gnuplot, but
% fltk can't.
if strcmp(graphics_toolkit(), 'fltk') && any(strcmp(available_graphics_toolkits(), 'gnuplot'))
  graphics_toolkit('gnuplot');
end
if ~strcmp(graphics_toolkit(), 'fltk')
  set(0, 'defaultfigurevisible', 'off');
end
% (Octave would say in the output of the first figure that qt is better)
warning('off', 'Octave:gnuplot-graphics');
end
