function result = run_lumen_peak_hours(dataFile, showFigures)
% RUN_LUMEN_PEAK_HOURS  LUMEN peak hours analysis.
%
%   run_lumen_peak_hours()                 use the default data file
%   run_lumen_peak_hours('my.csv', true)   use my.csv and show the graphs
%
%   1. Load the snapshot log (.csv or SQLite .db)
%   2. Work out a typical weekday (7 AM to 11 PM) for every floor
%   3. Save web/src/data/peakHours.json for the website
%   4. Save the graphs in matlab/output/

if nargin < 1
    dataFile = '';
end
if nargin < 2
    showFigures = false;
end

matlabFolder = fileparts(mfilename('fullpath'));
repoFolder = fileparts(matlabFolder);
outputFolder = fullfile(matlabFolder, 'output');
cfg = jsondecode(fileread(fullfile(repoFolder, 'server', 'config', 'floors.json')));
hours = 7:23;

%% 1. Load the data
[tbl, dataFile, source] = loadData(repoFolder, dataFile);
fprintf('Loaded %d rows from %s (%s)\n', height(tbl), dataFile, source);

% Times are saved in UTC like "2026-11-16T10:30Z". Convert to local time.
times = datetime(extractBefore(tbl.minute, 17), 'InputFormat', 'yyyy-MM-dd''T''HH:mm', 'TimeZone', 'UTC');
times.TimeZone = cfg.timezone;

% Keep only weekday rows, inside our hours, from working sensors, on real floors.
keep = ~isnat(times) & ~isweekend(times) & ismember(hour(times), hours) ...
     & tbl.stale == 0 & ~isnan(tbl.on_floor) & ismember(tbl.floor, [cfg.floors.floor]);
tbl = tbl(keep, :);
tblHour = hour(times(keep));
if height(tbl) == 0
    error('No usable weekday rows between %d:00 and %d:00 (%s).', hours(1), hours(end), cfg.timezone);
end

%% 2. Work out each floor
numFloors = length(cfg.floors);
allFloors = containers.Map();            % "8" -> results for floor 8, etc.
allPercent = zeros(numFloors, length(hours));
allNoise = zeros(numFloors, length(hours));
summary = zeros(numFloors, 11);

for i = 1:numFloors
    floorNum = cfg.floors(i).floor;
    capacity = cfg.floors(i).capacity;
    people = NaN(1, length(hours));
    noise = NaN(1, length(hours));

    for h = 1:length(hours)
        rows = tbl.floor == floorNum & tblHour == hours(h);
        if any(rows)
            % Average people, kept between 0 and the number of seats.
            seated = min(max(tbl.on_floor(rows), 0), capacity);
            people(h) = round(mean(seated));

            % Average noise (energy average, "Leq"). Ignore silly readings.
            db = tbl.noise_db(rows);
            db = db(db >= 20 & db <= 110);
            if ~isempty(db)
                noise(h) = round(10 * log10(mean(10 .^ (db / 10))), 1);
            end
        end
    end

    % Fill in any missing hours.
    if any(isnan(people))
        warning('Floor %d is missing people data for %d hour(s). Filling the gaps.', floorNum, sum(isnan(people)));
    end
    if any(isnan(noise))
        warning('Floor %d is missing noise data for %d hour(s). Filling the gaps.', floorNum, sum(isnan(noise)));
    end
    if all(isnan(people))
        people(:) = 0;
    end
    if all(isnan(noise))
        noise(:) = 45;
    end
    people = round(fillmissing(people, 'linear', 'EndValues', 'nearest'));
    noise = round(fillmissing(noise, 'linear', 'EndValues', 'nearest'), 1);

    % Busiest, quietest and loudest hours.
    [peakPeople, p] = max(people);
    [quietDb, q] = min(noise);
    [loudDb, l] = max(noise);
    peakPercent = round(100 * peakPeople / capacity, 1);

    % How much does noise go up with each extra person? (straight line fit)
    r2 = 0;
    slope = 0;
    if length(unique(people)) > 1 && length(unique(noise)) > 1
        R = corrcoef(people, noise);
        r2 = round(R(1, 2)^2, 3);
        lineFit = polyfit(people, noise, 1);
        slope = round(lineFit(1), 3);
    end

    stats.trend_people = round(movmean(people, 3), 1);    % 3-hour moving average
    stats.trend_noise_db = round(movmean(noise, 3), 1);
    stats.peak_hour = hours(p);
    stats.peak_people = peakPeople;
    stats.peak_utilization_pct = peakPercent;
    stats.quietest_hour = hours(q);
    stats.quietest_db = quietDb;
    stats.loudest_hour = hours(l);
    stats.loudest_db = loudDb;
    stats.traffic_noise_r2 = r2;
    stats.noise_slope_db_per_person = slope;

    allFloors(num2str(floorNum)) = struct('people', people, 'noise_db', noise, 'matlab', stats);
    allPercent(i, :) = 100 * people / capacity;
    allNoise(i, :) = noise;
    summary(i, :) = [floorNum, capacity, hours(p), peakPeople, peakPercent, ...
                     hours(q), quietDb, hours(l), loudDb, r2, slope];

    plotFloor(floorNum, capacity, hours, people, noise, stats, outputFolder, showFigures);
end

disp(array2table(summary, 'VariableNames', {'floor', 'capacity', 'peak_hour', 'peak_people', ...
    'peak_pct', 'quietest_hour', 'quietest_db', 'loudest_hour', 'loudest_db', 'r2', 'slope'}));

%% 3. Save the JSON file for the website
result.source = source;
if strcmp(source, 'measured')
    result.description = 'Typical weekday, measured sensor averages computed via MATLAB';
else
    result.description = 'Typical weekday, sample sensor snapshot averages computed via MATLAB';
end
result.pipeline.engine = 'MATLAB';
result.pipeline.script = 'matlab/run_lumen_peak_hours.m';
result.pipeline.timezone = cfg.timezone;
result.pipeline.sample_count = height(tbl);
result.pipeline.people_method = 'hourly weekday mean occupancy clamped to [0, capacity]';
result.pipeline.noise_method = 'energetic Leq mean 10*log10(mean(10^(dB/10)))';
result.pipeline.trend_method = '3-hour centered moving mean via MATLAB movmean(x, 3)';
result.hours = hours;
result.floors = allFloors;

jsonFile = fullfile(repoFolder, 'web', 'src', 'data', 'peakHours.json');
fid = fopen(jsonFile, 'w');
fprintf(fid, '%s\n', jsonencode(result, 'PrettyPrint', true));
fclose(fid);
fprintf('Saved %s\n', jsonFile);

%% 4. Overview graph of all floors
names = cell(1, numFloors);
for i = 1:numFloors
    names{i} = sprintf('Floor %d', cfg.floors(i).floor);
end
fig = figure('Visible', showFigures, 'Position', [80, 80, 1280, 680]);
subplot(2, 1, 1);
plot(hours, allPercent, '-o', 'LineWidth', 1.5);
yline(100, 'r--', '100% Full');
title('How full each floor is (% of seats taken)');
ylabel('Occupancy (%)');
legend(names, 'Location', 'eastoutside');
grid on;

subplot(2, 1, 2);
plot(hours, allNoise, '-o', 'LineWidth', 1.5);
yline(45, 'g--', '45 dB Quiet');
yline(60, 'r--', '60 dB Social');
title('Noise on each floor (dB)');
xlabel('Hour of day');
ylabel('Noise (dB)');
legend(names, 'Location', 'eastoutside');
grid on;
saveGraph(fig, outputFolder, 'slc_all_floors_peak_hours', showFigures);
fprintf('Saved graphs in %s\n', outputFolder);
end


function [tbl, dataFile, source] = loadData(repoFolder, dataFile)
% Pick a data file (if none was given) and read it into a table.
if isempty(dataFile)
    choices = {fullfile(repoFolder, 'server', 'data', 'lumen.db'), ...
               fullfile(repoFolder, 'matlab', 'snapshots.csv'), ...
               fullfile(repoFolder, 'matlab', 'sample_snapshots.csv')};
    for k = 1:length(choices)
        if isfile(choices{k})
            dataFile = choices{k};
            break;
        end
    end
end
if ~isfile(dataFile)
    error('No snapshot file found.');
end

% Files with "sample" or "sim" in the name hold made-up data.
[~, name, ext] = fileparts(dataFile);
if contains(lower(name), 'sample') || contains(lower(name), 'sim')
    source = 'sample';
else
    source = 'measured';
end

columns = {'minute', 'floor', 'on_floor', 'seats_free', 'capacity', 'noise_db', 'stale'};
query = 'SELECT minute, floor, on_floor, seats_free, capacity, noise_db, stale FROM snapshots';
tbl = [];

if strcmpi(ext, '.csv')
    tbl = readCsv(dataFile);
elseif ~ismember(lower(ext), {'.db', '.sqlite', '.sqlite3'})
    error('Unsupported file type "%s". Use .csv, .db or .sqlite.', ext);
elseif exist('sqlite', 'file')
    % SQLite database, read with the Database Toolbox if it is installed.
    try
        conn = sqlite(dataFile, 'readonly');
        tbl = fetch(conn, query);
        close(conn);
        if iscell(tbl)
            tbl = cell2table(tbl, 'VariableNames', columns);
        end
    catch err
        warning('sqlite() failed (%s). Trying the sqlite3 tool instead.', err.message);
        tbl = [];
    end
end

if isempty(tbl) && ~strcmpi(ext, '.csv')
    % SQLite database without the Database Toolbox: use the sqlite3 tool
    % to copy it to a temporary CSV. Never pass risky characters to the shell.
    if any(ismember(dataFile, ['"`$;&|', newline, char(13)]))
        error('The file path has special characters, so it will not be passed to sqlite3: %s', dataFile);
    end
    tempCsv = [tempname, '.csv'];
    if system(sprintf('sqlite3 -header -csv "%s" "%s" > "%s"', dataFile, query, tempCsv)) ~= 0
        error('Could not read %s. Run "npm run export:snapshots" to make a CSV instead.', dataFile);
    end
    tbl = readCsv(tempCsv);
    delete(tempCsv);
end

% Make sure every column is there and the numbers are plain doubles.
tbl.minute = string(tbl.minute);
for c = 2:length(columns)
    tbl.(columns{c}) = double(tbl.(columns{c}));
end
end


function tbl = readCsv(csvFile)
% Read a CSV file, keeping the "minute" column as text.
opts = detectImportOptions(csvFile);
opts = setvartype(opts, 'minute', 'string');
tbl = readtable(csvFile, opts);
end


function plotFloor(floorNum, capacity, hours, people, noise, stats, outputFolder, showFigures)
% Two graphs side by side for one floor: foot traffic and noise.
green = [0.24, 0.86, 0.59];
gold = [0.96, 0.71, 0.00];
red = [0.95, 0.37, 0.37];

fig = figure('Visible', showFigures, 'Position', [60, 80, 1280, 500]);
sgtitle(sprintf('SLC Floor %d - Typical Weekday Peak Hours', floorNum));

% Left: one bar per hour. Green = 10+ free seats, gold = under 10, red = full.
subplot(1, 2, 1);
hold on;
for h = 1:length(hours)
    freeSeats = capacity - people(h);
    if freeSeats >= 10
        barColor = green;
    elseif freeSeats > 0
        barColor = gold;
    else
        barColor = red;
    end
    bar(hours(h), people(h), 0.7, 'FaceColor', barColor);
end
plot(hours, stats.trend_people, 'k--', 'LineWidth', 1.5);
yline(capacity, 'b--', sprintf('Capacity (%d)', capacity));
text(stats.peak_hour, stats.peak_people + 2, sprintf('Peak, %d', stats.peak_people), ...
    'HorizontalAlignment', 'center', 'FontWeight', 'bold');
ylim([0, capacity * 1.15]);
title(sprintf('Foot traffic - busiest at %d:00 (%d of %d seats)', ...
    stats.peak_hour, stats.peak_people, capacity));
xlabel('Hour of day');
ylabel('People on floor');
grid on;

% Right: noise line over green (quiet), gold (chatter) and red (social) bands.
subplot(1, 2, 2);
hold on;
yLow = 25;
yHigh = max(65, max(noise) + 5);
x = [hours(1), hours(end), hours(end), hours(1)];
fill(x, [yLow, yLow, 45, 45], green, 'FaceAlpha', 0.15, 'EdgeColor', 'none');
fill(x, [45, 45, 60, 60], gold, 'FaceAlpha', 0.15, 'EdgeColor', 'none');
fill(x, [60, 60, yHigh, yHigh], red, 'FaceAlpha', 0.15, 'EdgeColor', 'none');
plot(hours, stats.trend_noise_db, 'k:', 'LineWidth', 1.5);
plot(hours, noise, 'b-o', 'LineWidth', 2);
plot(stats.quietest_hour, stats.quietest_db, 'ko', 'MarkerSize', 12, 'LineWidth', 2);
text(stats.quietest_hour, stats.quietest_db + 2, sprintf('Quietest, %.1f dB', stats.quietest_db), ...
    'HorizontalAlignment', 'center', 'FontWeight', 'bold');
ylim([yLow, yHigh]);
title(sprintf('Noise - quietest at %d:00 (%.1f dB), R^2 = %.2f, +%.2f dB per person', ...
    stats.quietest_hour, stats.quietest_db, stats.traffic_noise_r2, stats.noise_slope_db_per_person));
xlabel('Hour of day');
ylabel('Noise (dB)');
grid on;

saveGraph(fig, outputFolder, sprintf('floor_%d_peak_hours', floorNum), showFigures);
end


function saveGraph(fig, outputFolder, name, showFigures)
% Save a figure as PNG and SVG, then close it unless we want to see it.
if ~isfolder(outputFolder)
    mkdir(outputFolder);
end
print(fig, fullfile(outputFolder, [name, '.png']), '-dpng', '-r200');
try
    print(fig, fullfile(outputFolder, [name, '.svg']), '-dsvg');
catch
    % Some computers without a screen cannot make SVG files. That is OK.
end
if ~showFigures
    close(fig);
end
end
