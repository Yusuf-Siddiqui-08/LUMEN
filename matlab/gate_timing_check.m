% gate_timing_check  how far apart the two laser beams should be
%
%   a person walks through 2 beams s apart at speed v
%   the torso is D deep and the firmware ignores any break under tau (40 ms)
%
%   rule 1 overlap  both beams must be blocked together for longer than tau
%                   (D - s) / v > tau      if not the gate thinks you turned back
%   rule 2 lead     beam A must break at least tau before beam B
%                   s / v >= tau            so the order is clear past the filter
%   rule 3 timeout  the crossing must finish inside 2 s
%                   (D + s) / v + tau < 2
%
%   numbers come from the hardware page 12 cm spacing 25 to 30 cm torso
%   1.3 m/s walking 40 ms and 2 s filters

tau = 0.040;        % filter time in seconds
timeout = 2.0;      % crossing must finish in this many seconds
D = 0.25;           % thinnest torso depth in metres worst case
Dthick = 0.30;      % thickest torso depth
walk = 1.3;         % normal walking speed m/s
jog = 3.0;          % fast walk or jog m/s

% ---------- table 2 try different spacings ----------
spacings = [0.06, 0.09, 0.12, 0.15, 0.20];          % beam spacing options in metres
vMax = zeros(length(spacings), 1);                  % fastest speed that still counts right
vMin = zeros(length(spacings), 1);                  % slowest speed that still counts right
leadAtWalk = zeros(length(spacings), 1);            % ms between beam A and beam B at walking speed
overlapAtWalk = zeros(length(spacings), 1);         % ms both beams blocked at walking speed

for k = 1:length(spacings)
    s = spacings(k);
    vMax(k) = min(s / tau, (D - s) / tau);          % rule 2 and rule 1 both give a top speed take the lower
    vMin(k) = (D + s) / (timeout - tau);            % rule 3 gives a bottom speed
    leadAtWalk(k) = round(1000 * s / walk);         % s / v in ms
    overlapAtWalk(k) = round(1000 * (D - s) / walk);   % (D - s) / v in ms
end
vMax = round(max(vMax, 0), 2);   % negative means it never works
vMin = round(vMin, 2);

result = table(100 * spacings', vMin, vMax, leadAtWalk, overlapAtWalk, 'VariableNames', ...
    {'spacing_cm', 'min_speed_m_s', 'max_speed_m_s', 'lead_at_1_3_ms', 'overlap_at_1_3_ms'});
disp(result);

% best spacing is where rule 1 and rule 2 meet s = D / 2
fprintf('best spacing for a %.0f cm torso is %.1f cm (works up to %.2f m/s)\n', 100 * D, 100 * D / 2, D / 2 / tau);

% ---------- figure 3 safe region of spacing vs speed ----------
v = linspace(0.1, 4, 200);           % walking speeds to draw
leadLine = 100 * tau * v;            % rule 2 spacing must be above this line cm
overlapThin = 100 * (D - tau * v);   % rule 1 for 25 cm torso spacing must be below this
overlapThick = 100 * (Dthick - tau * v);   % same for 30 cm torso

fig = figure('Position', [100, 100, 760, 460]);
hold on;
fill([v, fliplr(v)], [leadLine, fliplr(max(overlapThin, leadLine))], [0.24, 0.86, 0.59], ...
    'FaceAlpha', 0.25, 'EdgeColor', 'none');                          % green area where 25 cm torso works
plot(v, leadLine, 'b-', 'LineWidth', 2);                               % rule 2 line
plot(v, overlapThin, 'r-', 'LineWidth', 2);                            % rule 1 line thin torso
plot(v, overlapThick, 'r--', 'LineWidth', 1.5);                        % rule 1 line thick torso
yline(12, 'k-', 'chosen: 12 cm', 'LineWidth', 1.5);                    % our spacing
xline(walk, 'k:', 'walk 1.3 m/s');                                     % normal walking
xline(jog, 'k:', 'jog 3.0 m/s');                                       % fast
xlabel('Walking speed v (m/s)');
ylabel('Beam spacing s (cm)');
title('Beam spacing that counts correctly (40 ms filter)');
legend({'works for 25 cm torso', 'lead limit s = \tau v', 'overlap limit, 25 cm torso', ...
        'overlap limit, 30 cm torso'}, 'Location', 'northeast');
ylim([0, 30]);
xlim([0.1, 4]);
grid on;

outputFolder = fullfile(fileparts(mfilename('fullpath')), 'output');
if ~isfolder(outputFolder)
    mkdir(outputFolder);   % make output folder if missing
end
print(fig, fullfile(outputFolder, 'gate_spacing_design_space.png'), '-dpng', '-r200');   % save png
