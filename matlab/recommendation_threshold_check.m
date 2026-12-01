% recommendation_threshold_check  sensitivity check for the 15 free seat rule
%
%   the website recommends the lowest floor with at least T free seats
%   if no floor has T free it falls back to the floor with the most free seats
%   this script tries different T values on the typical weekday from
%   run_lumen_peak_hours.m and shows what each T would do
%
%   run run_lumen_peak_hours.m first so peakHours.json is up to date

matlabFolder = fileparts(mfilename('fullpath'));   % folder this file lives in
repoFolder = fileparts(matlabFolder);              % one folder up is repo root
data = jsondecode(fileread(fullfile(repoFolder, 'web', 'src', 'data', 'peakHours.json')));   % typical weekday
cfg = jsondecode(fileread(fullfile(repoFolder, 'server', 'config', 'floors.json')));         % seats per floor

hours = data.hours';                 % 7 to 23
floorNums = sort([cfg.floors.floor]);   % 2 to 8 lowest first
thresholds = [5, 10, 15, 20, 25, 30];   % T values to try 15 is what the site uses

% free seats table rows are hours columns are floors
free = zeros(length(hours), length(floorNums));
for f = 1:length(floorNums)
    n = floorNums(f);
    capacity = cfg.floors([cfg.floors.floor] == n).capacity;   % seats on this floor
    people = data.floors.(['x', num2str(n)]).people;            % jsondecode turns "8" into x8
    free(:, f) = max(0, capacity - people);                     % free seats never below 0
end

% results one row per T
foundPct = zeros(length(thresholds), 1);    % % of hours where some floor has T free
meanFloor = zeros(length(thresholds), 1);   % avg floor number we send people to
meanFree = zeros(length(thresholds), 1);    % avg free seats at the floor we pick
minFree = zeros(length(thresholds), 1);     % worst case free seats at the floor we pick

for t = 1:length(thresholds)
    T = thresholds(t);
    picked = zeros(length(hours), 1);       % floor picked each hour
    pickedFree = zeros(length(hours), 1);   % free seats there
    found = 0;
    for h = 1:length(hours)
        ok = find(free(h, :) >= T, 1);      % first floor from the bottom with T free
        if ~isempty(ok)
            found = found + 1;
            pick = ok;
        else
            [~, pick] = max(free(h, :));    % fallback most free ties go to lower floor
        end
        picked(h) = floorNums(pick);
        pickedFree(h) = free(h, pick);
    end
    foundPct(t) = round(100 * found / length(hours), 1);
    meanFloor(t) = round(mean(picked), 2);
    meanFree(t) = round(mean(pickedFree), 1);
    minFree(t) = min(pickedFree);
end

% print table 1
result = table(thresholds', foundPct, meanFloor, meanFree, minFree, 'VariableNames', ...
    {'threshold_seats', 'hours_rule_finds_floor_pct', 'mean_floor_sent_to', 'mean_free_at_pick', 'min_free_at_pick'});
disp(result);

% figure 2 two lines vs threshold
fig = figure('Position', [100, 100, 900, 380]);
subplot(1, 2, 1);
plot(thresholds, foundPct, '-o', 'LineWidth', 2);
xline(15, 'r--', 'used: 15');   % mark the value the site uses
xlabel('Threshold T (free seats)');
ylabel('Weekday hours a floor qualifies (%)');
title('How often the rule finds a floor');
grid on;

subplot(1, 2, 2);
plot(thresholds, meanFree, '-o', 'LineWidth', 2);
hold on;
plot(thresholds, minFree, '-s', 'LineWidth', 2);
xline(15, 'r--', 'used: 15');
xlabel('Threshold T (free seats)');
ylabel('Free seats at recommended floor');
legend({'average', 'worst hour'}, 'Location', 'southeast');
title('Room left where we send people');
grid on;

outputFolder = fullfile(matlabFolder, 'output');
if ~isfolder(outputFolder)
    mkdir(outputFolder);   % make output folder if missing
end
print(fig, fullfile(outputFolder, 'threshold_sensitivity.png'), '-dpng', '-r200');   % save png
