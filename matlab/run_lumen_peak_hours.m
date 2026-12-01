function dataset = run_lumen_peak_hours(inputPath, showFigures)
% RUN_LUMEN_PEAK_HOURS  Main script for the LUMEN peak hours analysis.
%
%   dataset = run_lumen_peak_hours()
%   dataset = run_lumen_peak_hours(inputPath, showFigures)
%
%   Steps:
%     1. Read the floor list (seats and time zone) from server/config/floors.json
%     2. Load the snapshot log (SQLite or CSV)
%     3. Work out the typical weekday from 7 AM to 11 PM for each floor
%     4. Save web/src/data/peakHours.json for the website
%     5. Save the graphs in matlab/output/
%
%   Everything is in this one file. The helper functions are further down:
%     load_lumen_snapshots    - reads the SQLite or CSV log
%     compute_peak_hours      - does the maths for each floor and hour
%     export_peak_hours_json  - writes peakHours.json
%     plot_peak_hours_graphs  - draws and saves the graphs

if nargin < 1
    inputPath = '';
end
if nargin < 2
    showFigures = false;
end

% Folders
matlabFolder = fileparts(mfilename('fullpath'));
repoFolder = fileparts(matlabFolder);

% Step 1: floor config
configFile = fullfile(repoFolder, 'server', 'config', 'floors.json');
if ~isfile(configFile)
    error('Cannot find the floors config file: %s', configFile);
end
floorsCfg = jsondecode(fileread(configFile));

% Step 2: load data
[tbl, meta] = load_lumen_snapshots(repoFolder, char(inputPath));
fprintf('[LUMEN MATLAB] Loaded %d snapshot rows from %s (%s)\n', ...
    meta.rowCount, meta.sourceFile, meta.sourceKind);

% Step 3: crunch the numbers
hours = 7:23;
dataset = compute_peak_hours(tbl, floorsCfg, hours, meta.sourceKind);

fprintf('\n=== LUMEN Typical-Weekday Summary (%s) ===\n', dataset.timezone);
disp(dataset.summaryTable);

% Step 4: save JSON for the website
jsonFile = fullfile(repoFolder, 'web', 'src', 'data', 'peakHours.json');
export_peak_hours_json(dataset, jsonFile);
fprintf('[LUMEN MATLAB] Wrote %s\n', jsonFile);

% Step 5: graphs
outputFolder = fullfile(matlabFolder, 'output');
plot_peak_hours_graphs(dataset, outputFolder, showFigures);
fprintf('[LUMEN MATLAB] Generated both peak-hour graphs (PNG + SVG) in %s\n', outputFolder);
end


% =====================================================================
%  LOAD_LUMEN_SNAPSHOTS
% =====================================================================

function [tbl, meta] = load_lumen_snapshots(repoRoot, inputPath)
% LOAD_LUMEN_SNAPSHOTS  Load the floor snapshot log from a SQLite or CSV file.
%
%   [tbl, meta] = load_lumen_snapshots(repoRoot)
%   [tbl, meta] = load_lumen_snapshots(repoRoot, inputPath)
%
%   If no inputPath is given, look for these files in order:
%     1. server/data/lumen.db         (real sensor log, SQLite)
%     2. matlab/snapshots.csv         (real sensor log, exported to CSV)
%     3. matlab/sample_snapshots.csv  (sample data that comes with the repo)

if nargin < 2
    inputPath = '';
end

% ---------- Step 1: pick the file to read ----------
if isempty(inputPath)
    dbFile     = fullfile(repoRoot, 'server', 'data', 'lumen.db');
    csvFile    = fullfile(repoRoot, 'matlab', 'snapshots.csv');
    sampleFile = fullfile(repoRoot, 'matlab', 'sample_snapshots.csv');

    if isfile(dbFile)
        inputPath = dbFile;
        sourceKind = 'measured';
    elseif isfile(csvFile)
        inputPath = csvFile;
        sourceKind = 'measured';
    elseif isfile(sampleFile)
        inputPath = sampleFile;
        sourceKind = 'sample';
    else
        error('No snapshot file found. Expected server/data/lumen.db, matlab/snapshots.csv, or matlab/sample_snapshots.csv.');
    end
else
    if ~isfile(inputPath)
        error('Snapshot file not found: %s', inputPath);
    end

    % A file with "sample" or "sim" in its name is sample data.
    [~, fileName, ~] = fileparts(inputPath);
    fileName = lower(fileName);
    if contains(fileName, 'sample') || contains(fileName, 'sim')
        sourceKind = 'sample';
    else
        sourceKind = 'measured';
    end
end

% ---------- Step 2: read the file ----------
[~, ~, ext] = fileparts(inputPath);
ext = lower(ext);

if strcmp(ext, '.db') || strcmp(ext, '.sqlite') || strcmp(ext, '.sqlite3')
    tbl = readSqliteFile(inputPath);
elseif strcmp(ext, '.csv')
    tbl = readCsvFile(inputPath);
else
    error('Unsupported file type "%s". Use .db, .sqlite or .csv.', ext);
end

% ---------- Step 3: make sure every column we need is there ----------
neededColumns = {'minute', 'floor', 'on_floor', 'seats_free', 'capacity', 'noise_db', 'stale'};
for i = 1:length(neededColumns)
    if ~ismember(neededColumns{i}, tbl.Properties.VariableNames)
        error('Snapshot table is missing the column: %s', neededColumns{i});
    end
end

% ---------- Step 4: make the number columns plain numbers ----------
if ~isdatetime(tbl.minute)
    tbl.minute = string(tbl.minute);
end
tbl.floor      = double(tbl.floor);
tbl.on_floor   = double(tbl.on_floor);
tbl.seats_free = double(tbl.seats_free);
tbl.capacity   = double(tbl.capacity);
tbl.noise_db   = double(tbl.noise_db);
tbl.stale      = double(tbl.stale);

meta.sourceKind = sourceKind;
meta.sourceFile = inputPath;
meta.rowCount   = height(tbl);
end


function tbl = readCsvFile(csvPath)
% Read a CSV file. Keep the "minute" column as text.
opts = detectImportOptions(csvPath, 'TextType', 'string');
if ismember('minute', opts.VariableNames)
    opts = setvartype(opts, 'minute', 'string');
end
tbl = readtable(csvPath, opts);
end


function tbl = readSqliteFile(dbPath)
% Read the "snapshots" table from a SQLite database file.
columnNames = {'minute', 'floor', 'on_floor', 'seats_free', 'capacity', 'noise_db', 'stale'};
query = 'SELECT minute, floor, on_floor, seats_free, capacity, noise_db, stale FROM snapshots ORDER BY minute ASC, floor DESC';

% Option A: use the Database Toolbox sqlite() function if it is installed.
if exist('sqlite', 'file')
    try
        conn = sqlite(dbPath, 'readonly');
        data = fetch(conn, query);
        close(conn);
        if iscell(data)
            tbl = cell2table(data, 'VariableNames', columnNames);
        else
            tbl = data;
        end
        return;
    catch err
        warning('sqlite() failed (%s). Trying the sqlite3 command line tool instead.', err.message);
    end
end

% Option B: use the sqlite3 command line tool to save a temporary CSV file.
% Do not pass paths with special shell characters to the command line.
badChars = '"`$;&|';
if any(ismember(dbPath, badChars)) || contains(dbPath, newline) || contains(dbPath, char(13))
    error('The database path has special characters, so it will not be passed to sqlite3: %s', dbPath);
end

tempCsv = [tempname, '.csv'];
command = sprintf('sqlite3 -header -csv "%s" "%s;" > "%s"', dbPath, query, tempCsv);
[status, output] = system(command);

if status ~= 0 || ~isfile(tempCsv)
    if isfile(tempCsv)
        delete(tempCsv);
    end
    error(['Could not read %s (no Database Toolbox, and sqlite3 exited with %d: %s). ', ...
           'Export a CSV first with "npm run export:snapshots".'], dbPath, status, strtrim(output));
end

tbl = readCsvFile(tempCsv);
delete(tempCsv);
end


% =====================================================================
%  COMPUTE_PEAK_HOURS
% =====================================================================

function dataset = compute_peak_hours(tbl, floorsCfg, targetHours, sourceKind, sourceDesc)
% COMPUTE_PEAK_HOURS  Work out the typical weekday for every floor.
%
%   dataset = compute_peak_hours(tbl, floorsCfg, targetHours, sourceKind, sourceDesc)
%
%   For every floor and every hour this finds:
%     - people:   average number of people on the floor
%     - noise_db: average noise level (energy average, called Leq)
%   It also finds a 3-hour moving average, the busiest / quietest / loudest
%   hour, and how strongly noise goes up with people (R^2 and slope).

if nargin < 3
    targetHours = 7:23;
end
if nargin < 4
    sourceKind = 'sample';
end
if nargin < 5
    sourceDesc = '';
end

% ---------- Time zone ----------
timeZone = 'America/Toronto';
if isfield(floorsCfg, 'timezone') && ~isempty(floorsCfg.timezone)
    timeZone = char(floorsCfg.timezone);
end

% ---------- Description text ----------
if isempty(sourceDesc)
    if strcmp(sourceKind, 'measured')
        sourceDesc = 'Typical weekday, measured sensor averages computed via MATLAB';
    else
        sourceDesc = 'Typical weekday, sample sensor snapshot averages computed via MATLAB';
    end
end

% ---------- Turn the "minute" text into local times ----------
% The log stores UTC times like "2026-11-16T10:30Z".
if isdatetime(tbl.minute)
    times = tbl.minute;
    if isempty(times.TimeZone)
        times.TimeZone = 'UTC';
    end
else
    try
        times = datetime(tbl.minute, 'InputFormat', 'yyyy-MM-dd''T''HH:mm''Z''', 'TimeZone', 'UTC');
    catch
        % Same thing but with seconds, like "2026-11-16T10:30:00Z".
        times = datetime(tbl.minute, 'InputFormat', 'yyyy-MM-dd''T''HH:mm:ss''Z''', 'TimeZone', 'UTC');
    end
end
times.TimeZone = timeZone;     % convert UTC to local time
localHour = hour(times);

% ---------- List of floors from the config ----------
floorList = floorsCfg.floors;
numFloors = length(floorList);
floorNumbers = zeros(1, numFloors);
for i = 1:numFloors
    if iscell(floorList)
        floorNumbers(i) = floorList{i}.floor;
    else
        floorNumbers(i) = floorList(i).floor;
    end
end

% ---------- Keep only the rows we want ----------
% No weekends, no stale (broken sensor) rows, only our hours, only real floors.
keep = ~isnat(times) ...
     & ~isweekend(times) ...
     & tbl.stale == 0 ...
     & ismember(localHour, targetHours) ...
     & ismember(tbl.floor, floorNumbers) ...
     & ~isnan(tbl.on_floor);

tbl = tbl(keep, :);
localHour = localHour(keep);

if height(tbl) == 0
    error('No weekday rows found between hours %d and %d (%s).', ...
        targetHours(1), targetHours(end), timeZone);
end

numHours = length(targetHours);

% Columns for the summary table printed in the Command Window.
sumFloor    = zeros(numFloors, 1);
sumCapacity = zeros(numFloors, 1);
sumPeakHour = zeros(numFloors, 1);
sumPeakPeople = zeros(numFloors, 1);
sumPeakPct  = zeros(numFloors, 1);
sumQuietHour = zeros(numFloors, 1);
sumQuietDb  = zeros(numFloors, 1);
sumLoudHour = zeros(numFloors, 1);
sumLoudDb   = zeros(numFloors, 1);
sumR2       = zeros(numFloors, 1);
sumSlope    = zeros(numFloors, 1);

% ---------- Go through each floor ----------
for f = 1:numFloors
    if iscell(floorList)
        floorInfo = floorList{f};
    else
        floorInfo = floorList(f);
    end
    floorNum = double(floorInfo.floor);
    capacity = double(floorInfo.capacity);

    people  = NaN(1, numHours);
    noiseDb = NaN(1, numHours);

    for h = 1:numHours
        rows = (tbl.floor == floorNum) & (localHour == targetHours(h));
        if ~any(rows)
            continue;
        end

        % Average people. Never less than 0 or more than the seat count.
        seated = tbl.on_floor(rows);
        seated(seated < 0) = 0;
        seated(seated > capacity) = capacity;
        people(h) = round(mean(seated));

        % Average noise. Only use sensible readings (20 to 110 dB).
        db = tbl.noise_db(rows);
        db = db(~isnan(db) & db >= 20 & db <= 110);
        if ~isempty(db)
            % Energy average: Leq = 10 * log10( mean( 10^(dB/10) ) )
            leq = 10 * log10(mean(10 .^ (db / 10)));
            noiseDb(h) = round(leq, 1);
        end
    end

    % Fill in any missing hours.
    if all(isnan(people))
        warning('Floor %d has no people data. Using 0.', floorNum);
        people = zeros(1, numHours);
    elseif any(isnan(people))
        warning('Floor %d is missing %d hour(s) of people data. Filling the gaps.', floorNum, sum(isnan(people)));
        people = fillmissing(people, 'linear', 'EndValues', 'nearest');
        people(people < 0) = 0;
        people(people > capacity) = capacity;
        people = round(people);
    end

    if all(isnan(noiseDb))
        warning('Floor %d has no noise data. Using 45.0 dB.', floorNum);
        noiseDb = 45 * ones(1, numHours);
    elseif any(isnan(noiseDb))
        warning('Floor %d is missing %d hour(s) of noise data. Filling the gaps.', floorNum, sum(isnan(noiseDb)));
        noiseDb = round(fillmissing(noiseDb, 'linear', 'EndValues', 'nearest'), 1);
    end

    % 3-hour moving average (trend line).
    trendPeople = round(movmean(people, 3), 1);
    trendNoise  = round(movmean(noiseDb, 3), 1);

    % Busiest, quietest and loudest hours.
    [peakPeople, peakIndex] = max(people);
    peakHour = targetHours(peakIndex);
    peakPct  = round(100 * peakPeople / max(capacity, 1), 1);

    [quietDb, quietIndex] = min(noiseDb);
    quietHour = targetHours(quietIndex);

    [loudDb, loudIndex] = max(noiseDb);
    loudHour = targetHours(loudIndex);

    % Does noise go up when people go up? Fit a straight line.
    if length(unique(people)) > 1 && length(unique(noiseDb)) > 1
        R = corrcoef(people, noiseDb);
        r2 = round(R(1, 2)^2, 3);
        lineFit = polyfit(people, noiseDb, 1);
        slope = round(lineFit(1), 3);
    else
        r2 = 0;
        slope = 0;
    end

    % Save everything for this floor.
    floors(f).floor = floorNum;
    floors(f).capacity = capacity;
    floors(f).people = people;
    floors(f).noise_db = noiseDb;
    floors(f).trend_people = trendPeople;
    floors(f).trend_noise_db = trendNoise;
    floors(f).peak_hour = peakHour;
    floors(f).peak_people = peakPeople;
    floors(f).peak_utilization_pct = peakPct;
    floors(f).quietest_hour = quietHour;
    floors(f).quietest_db = quietDb;
    floors(f).loudest_hour = loudHour;
    floors(f).loudest_db = loudDb;
    floors(f).traffic_noise_r2 = r2;
    floors(f).noise_slope_db_per_person = slope;

    sumFloor(f) = floorNum;
    sumCapacity(f) = capacity;
    sumPeakHour(f) = peakHour;
    sumPeakPeople(f) = peakPeople;
    sumPeakPct(f) = peakPct;
    sumQuietHour(f) = quietHour;
    sumQuietDb(f) = quietDb;
    sumLoudHour(f) = loudHour;
    sumLoudDb(f) = loudDb;
    sumR2(f) = r2;
    sumSlope(f) = slope;
end

% ---------- Put it all together ----------
dataset.source = sourceKind;
dataset.description = sourceDesc;
dataset.timezone = timeZone;
dataset.sample_count = height(tbl);
dataset.hours = targetHours;
dataset.floors = floors;
dataset.summaryTable = table(sumFloor, sumCapacity, sumPeakHour, sumPeakPeople, sumPeakPct, ...
    sumQuietHour, sumQuietDb, sumLoudHour, sumLoudDb, sumR2, sumSlope, ...
    'VariableNames', {'floor', 'capacity', 'peak_hour', 'peak_people', 'peak_utilization_pct', ...
    'quietest_hour', 'quietest_db', 'loudest_hour', 'loudest_db', ...
    'traffic_noise_r2', 'noise_slope_db_per_person'});
end


% =====================================================================
%  EXPORT_PEAK_HOURS_JSON
% =====================================================================

function export_peak_hours_json(dataset, jsonPath)
% EXPORT_PEAK_HOURS_JSON  Write peakHours.json for the LUMEN website.
%
%   export_peak_hours_json(dataset, jsonPath)
%
%   The file is written one line at a time with fprintf so the floors stay
%   in the same order as the config (8 down to 2).

% Make the output folder if it does not exist yet.
outFolder = fileparts(jsonPath);
if ~isempty(outFolder) && ~isfolder(outFolder)
    mkdir(outFolder);
end

fid = fopen(jsonPath, 'w', 'n', 'UTF-8');
if fid == -1
    error('Could not open %s for writing.', jsonPath);
end

fprintf(fid, '{\n');
fprintf(fid, '  "source": %s,\n', jsonencode(char(dataset.source)));
fprintf(fid, '  "description": %s,\n', jsonencode(char(dataset.description)));
fprintf(fid, '  "pipeline": {\n');
fprintf(fid, '    "engine": "MATLAB",\n');
fprintf(fid, '    "script": "matlab/run_lumen_peak_hours.m",\n');
fprintf(fid, '    "timezone": %s,\n', jsonencode(char(dataset.timezone)));
fprintf(fid, '    "sample_count": %d,\n', round(dataset.sample_count));
fprintf(fid, '    "people_method": "hourly weekday mean occupancy clamped to [0, capacity]",\n');
fprintf(fid, '    "noise_method": "energetic Leq mean 10*log10(mean(10^(dB/10)))",\n');
fprintf(fid, '    "trend_method": "3-hour centered moving mean via MATLAB movmean(x, 3)"\n');
fprintf(fid, '  },\n');
fprintf(fid, '  "hours": %s,\n', numberList(dataset.hours, '%d'));
fprintf(fid, '  "floors": {\n');

numFloors = length(dataset.floors);
for i = 1:numFloors
    fl = dataset.floors(i);

    % JSON cannot hold NaN or Inf, so stop if we find one.
    allNumbers = [fl.people, fl.noise_db, fl.trend_people, fl.trend_noise_db, ...
                  fl.peak_hour, fl.peak_people, fl.peak_utilization_pct, ...
                  fl.quietest_hour, fl.quietest_db, fl.loudest_hour, fl.loudest_db, ...
                  fl.traffic_noise_r2, fl.noise_slope_db_per_person];
    if any(isnan(allNumbers)) || any(isinf(allNumbers))
        fclose(fid);
        error('Floor %d has NaN or Inf values, so it cannot be saved as JSON.', fl.floor);
    end

    fprintf(fid, '    "%d": {\n', fl.floor);
    fprintf(fid, '      "people": %s,\n', numberList(fl.people, '%d'));
    fprintf(fid, '      "noise_db": %s,\n', numberList(fl.noise_db, '%.1f'));
    fprintf(fid, '      "matlab": {\n');
    fprintf(fid, '        "trend_people": %s,\n', numberList(fl.trend_people, '%.1f'));
    fprintf(fid, '        "trend_noise_db": %s,\n', numberList(fl.trend_noise_db, '%.1f'));
    fprintf(fid, '        "peak_hour": %d,\n', round(fl.peak_hour));
    fprintf(fid, '        "peak_people": %d,\n', round(fl.peak_people));
    fprintf(fid, '        "peak_utilization_pct": %.1f,\n', fl.peak_utilization_pct);
    fprintf(fid, '        "quietest_hour": %d,\n', round(fl.quietest_hour));
    fprintf(fid, '        "quietest_db": %.1f,\n', fl.quietest_db);
    fprintf(fid, '        "loudest_hour": %d,\n', round(fl.loudest_hour));
    fprintf(fid, '        "loudest_db": %.1f,\n', fl.loudest_db);
    fprintf(fid, '        "traffic_noise_r2": %.3f,\n', fl.traffic_noise_r2);
    fprintf(fid, '        "noise_slope_db_per_person": %.3f\n', fl.noise_slope_db_per_person);
    fprintf(fid, '      }\n');

    % Every floor except the last one needs a comma after it.
    if i < numFloors
        fprintf(fid, '    },\n');
    else
        fprintf(fid, '    }\n');
    end
end

fprintf(fid, '  }\n');
fprintf(fid, '}\n');
fclose(fid);
end


function txt = numberList(values, numberFormat)
% Turn [1 2 3] into the text "[1, 2, 3]".
% numberFormat is '%d' for whole numbers or '%.1f' for one decimal place.
txt = '[';
for i = 1:length(values)
    txt = [txt, sprintf(numberFormat, values(i))];
    if i < length(values)
        txt = [txt, ', '];
    end
end
txt = [txt, ']'];
end


% =====================================================================
%  PLOT_PEAK_HOURS_GRAPHS
% =====================================================================

function plot_peak_hours_graphs(dataset, outputDir, showFigures)
% PLOT_PEAK_HOURS_GRAPHS  Make the peak hour graphs and save them as PNG + SVG.
%
%   plot_peak_hours_graphs(dataset, outputDir, showFigures)
%
%   For every floor, one picture with two graphs side by side:
%     left:  Foot Traffic by Hour (bars)
%     right: Noise by Hour (line)
%   Saved as floor_<n>_peak_hours.png and .svg
%
%   Plus one overview picture of all floors together:
%   Saved as slc_all_floors_peak_hours.png and .svg

if nargin < 3
    showFigures = false;
end

if ~isfolder(outputDir)
    mkdir(outputDir);
end

% ---------- Colours (red, green, blue values from 0 to 1) ----------
navy     = [0.043, 0.106, 0.227];   % page background   #0B1B3A
cardNavy = [0.075, 0.161, 0.322];   % graph background  #132952
blue     = [0.459, 0.678, 0.918];   % #75ADEA
green    = [0.239, 0.859, 0.588];   % #3DDB96
gold     = [0.957, 0.714, 0.004];   % #F4B601
red      = [0.949, 0.369, 0.369];   % #F25E5E
lightRed = [1.000, 0.561, 0.541];   % #FF8F8A
grey     = [0.788, 0.839, 0.933];   % #C9D6EE
white    = [1.000, 1.000, 1.000];

if showFigures
    visible = 'on';
else
    visible = 'off';
end

if strcmp(dataset.source, 'measured')
    sourceTag = 'Typical weekday | measured (MATLAB)';
else
    sourceTag = 'Typical weekday | sample (MATLAB)';
end

% Hour labels for the x axis, like '7a', '12p', '11p'.
hours = dataset.hours;
xLabels = cell(1, length(hours));
for i = 1:length(hours)
    xLabels{i} = hourLabel(hours(i), false);
end

numFloors = length(dataset.floors);

% =====================================================================
%  One picture per floor
% =====================================================================
for f = 1:numFloors
    fl = dataset.floors(f);
    floorNum = fl.floor;
    capacity = fl.capacity;
    people = fl.people;
    noiseDb = fl.noise_db;

    fig = figure('Name', sprintf('LUMEN Floor %d - Peak Hours (MATLAB)', floorNum), ...
                 'Color', navy, 'InvertHardcopy', 'off', ...
                 'Position', [60, 80, 1280, 500], 'Visible', visible);

    sgtitle(sprintf('SLC Floor %d - Typical Weekday Peak Hours (%s)', floorNum, sourceTag), ...
        'Color', white, 'FontWeight', 'bold', 'FontSize', 14);

    % ------------------ Graph 1: Foot Traffic by Hour ------------------
    subplot(1, 2, 1);
    hold on;
    set(gca, 'Color', cardNavy, 'XColor', grey, 'YColor', grey, ...
        'Box', 'off', 'TickDir', 'out', 'LineWidth', 1.0, 'FontSize', 10);

    % Draw each bar with a colour that shows how many seats are free.
    for i = 1:length(hours)
        freeSeats = capacity - people(i);
        if freeSeats >= 10
            barColor = green;
        elseif freeSeats > 0
            barColor = gold;
        else
            barColor = red;
        end
        bar(hours(i), people(i), 0.68, 'FaceColor', barColor, 'EdgeColor', 'none');
    end

    % White outline around the busiest bar.
    [peakPeople, peakIndex] = max(people);
    peakHour = hours(peakIndex);
    bar(peakHour, peakPeople, 0.68, 'FaceColor', 'none', 'EdgeColor', white, 'LineWidth', 1.8);

    % Capacity line.
    yline(capacity, '--', sprintf('Capacity (%d)', capacity), 'Color', blue, 'LineWidth', 1.2, ...
        'LabelHorizontalAlignment', 'left', 'LabelVerticalAlignment', 'bottom', 'FontSize', 9);

    % 3-hour trend line.
    trendLine1 = plot(hours, fl.trend_people, '--', 'Color', white, 'LineWidth', 1.7);

    % "Peak" label above the busiest bar.
    yTop = max([capacity, people, 1]);
    labelY = min(yTop * 1.08, peakPeople + max(1.8, yTop * 0.045));
    text(peakHour, labelY, sprintf('Peak, %d', peakPeople), 'Color', white, ...
        'FontWeight', 'bold', 'FontSize', 10, 'HorizontalAlignment', 'center');

    xlim([hours(1) - 0.7, hours(end) + 0.7]);
    ylim([0, ceil(yTop * 1.14)]);
    xticks(hours);
    xticklabels(xLabels);
    ylabel('People on floor', 'Color', grey, 'FontWeight', 'bold');
    title(sprintf('FOOT TRAFFIC BY HOUR - Busiest ~%s (%d of %d seats)', ...
        hourLabel(peakHour, true), peakPeople, capacity), ...
        'Color', white, 'FontSize', 11, 'FontWeight', 'bold');
    grid on;
    set(gca, 'GridColor', blue, 'GridAlpha', 0.16);

    % Invisible shapes, only used so the legend shows the three colours.
    greenKey = fill(NaN, NaN, green, 'EdgeColor', 'none');
    goldKey  = fill(NaN, NaN, gold, 'EdgeColor', 'none');
    redKey   = fill(NaN, NaN, red, 'EdgeColor', 'none');
    legend([greenKey, goldKey, redKey, trendLine1], ...
        {'10+ free', 'Under 10 free', sprintf('Full (%d)', capacity), '3-hr trend (movmean)'}, ...
        'Location', 'northeast', 'TextColor', grey, 'Color', navy, 'EdgeColor', blue, 'FontSize', 8.5);

    % ------------------ Graph 2: Noise by Hour ------------------
    subplot(1, 2, 2);
    hold on;
    set(gca, 'Color', cardNavy, 'XColor', grey, 'YColor', grey, ...
        'Box', 'off', 'TickDir', 'out', 'LineWidth', 1.0, 'FontSize', 10);

    % Y axis range, rounded to steps of 5 dB.
    yLow = floor((min(noiseDb) - 6) / 5) * 5;
    yLow = min(yLow, 40);
    yLow = max(yLow, 25);
    yHigh = ceil((max(noiseDb) + 4) / 5) * 5;
    yHigh = max(yHigh, 65);
    xLeft = hours(1) - 0.6;
    xRight = hours(end) + 0.6;

    % Coloured background bands: under 45 quiet, 45-60 chatter, over 60 social.
    fill([xLeft xRight xRight xLeft], [yLow yLow 45 45], green, 'FaceAlpha', 0.10, 'EdgeColor', 'none');
    fill([xLeft xRight xRight xLeft], [45 45 60 60], gold, 'FaceAlpha', 0.09, 'EdgeColor', 'none');
    fill([xLeft xRight xRight xLeft], [60 60 yHigh yHigh], red, 'FaceAlpha', 0.10, 'EdgeColor', 'none');

    yline(45, '--', '45 dB Quiet', 'Color', green, 'LineWidth', 1.2, ...
        'LabelHorizontalAlignment', 'left', 'LabelVerticalAlignment', 'bottom', 'FontSize', 8.5);
    yline(60, '--', '60 dB Social', 'Color', lightRed, 'LineWidth', 1.2, ...
        'LabelHorizontalAlignment', 'left', 'LabelVerticalAlignment', 'bottom', 'FontSize', 8.5);

    % Trend line and main noise line.
    trendLine2 = plot(hours, fl.trend_noise_db, ':', 'Color', white, 'LineWidth', 1.7);
    noiseLine  = plot(hours, noiseDb, '-', 'Color', blue, 'LineWidth', 2.4);

    % A dot on every hour, coloured by how loud it is.
    for i = 1:length(hours)
        dotColor = noiseColor(noiseDb(i), green, gold, lightRed);
        scatter(hours(i), noiseDb(i), 40, dotColor, 'filled', ...
            'MarkerEdgeColor', cardNavy, 'LineWidth', 1.0);
    end

    % Bigger dot with a white edge on the quietest hour.
    [quietDb, quietIndex] = min(noiseDb);
    quietHour = hours(quietIndex);
    scatter(quietHour, quietDb, 95, noiseColor(quietDb, green, gold, lightRed), 'filled', ...
        'MarkerEdgeColor', white, 'LineWidth', 1.8);

    % "Quietest" label. Put it below the dot if it would hit the top.
    labelY = quietDb + 2.2;
    if labelY > yHigh - 2
        labelY = quietDb - 2.6;
    end
    text(quietHour, labelY, sprintf('Quietest, %.1f dB', quietDb), 'Color', white, ...
        'FontWeight', 'bold', 'FontSize', 10, 'HorizontalAlignment', 'center');

    xlim([xLeft, xRight]);
    ylim([yLow, yHigh]);
    xticks(hours);
    xticklabels(xLabels);
    ylabel('Noise level (dB Leq)', 'Color', grey, 'FontWeight', 'bold');
    title(sprintf('NOISE BY HOUR - Quietest ~%s (%.1f dB) | R^2 = %.2f', ...
        hourLabel(quietHour, true), quietDb, fl.traffic_noise_r2), ...
        'Color', white, 'FontSize', 11, 'FontWeight', 'bold');
    grid on;
    set(gca, 'GridColor', blue, 'GridAlpha', 0.14);

    legend([noiseLine, trendLine2], ...
        {'Hourly Leq (dB)', sprintf('3-hr trend (+%.2f dB/person)', fl.noise_slope_db_per_person)}, ...
        'Location', 'northeast', 'TextColor', grey, 'Color', navy, 'EdgeColor', blue, 'FontSize', 8.5);

    % ------------------ Save ------------------
    savePicture(fig, fullfile(outputDir, sprintf('floor_%d_peak_hours', floorNum)), navy);
    if ~showFigures
        close(fig);
    end
end

% =====================================================================
%  Overview picture: all floors together
% =====================================================================
fig = figure('Name', 'LUMEN SLC Floors 2-8 - Typical Weekday Overview (MATLAB)', ...
             'Color', navy, 'InvertHardcopy', 'off', ...
             'Position', [80, 80, 1280, 680], 'Visible', visible);

sgtitle(sprintf('TMU SLC Floors 2-8 - Typical Weekday Comparison (%s)', sourceTag), ...
    'Color', white, 'FontWeight', 'bold', 'FontSize', 14);

lineColors = lines(numFloors);   % one colour per floor
legendNames = cell(1, numFloors);
for f = 1:numFloors
    legendNames{f} = sprintf('Floor %d (%d seats)', dataset.floors(f).floor, max(dataset.floors(f).capacity, 1));
end

% ------------------ Top: how full each floor is (%) ------------------
subplot(2, 1, 1);
hold on;
set(gca, 'Color', cardNavy, 'XColor', grey, 'YColor', grey, 'Box', 'off', 'FontSize', 10);
for f = 1:numFloors
    capacity = max(dataset.floors(f).capacity, 1);
    percentFull = 100 * dataset.floors(f).people / capacity;
    plot(hours, percentFull, '-o', 'LineWidth', 1.9, 'MarkerSize', 4, 'Color', lineColors(f, :));
end
yline(100, '--', '100% Full', 'Color', red, 'LineWidth', 1.1, ...
    'LabelHorizontalAlignment', 'left', 'FontSize', 9);
xlim([hours(1) - 0.5, hours(end) + 0.5]);
ylim([0, 108]);
xticks(hours);
xticklabels(xLabels);
ylabel('Occupancy (%)', 'Color', grey, 'FontWeight', 'bold');
title('FOOT TRAFFIC UTILIZATION BY FLOOR (% OF SEATS TAKEN)', 'Color', white, 'FontSize', 11);
grid on;
set(gca, 'GridColor', blue, 'GridAlpha', 0.16);
legend(legendNames, 'Location', 'eastoutside', 'TextColor', grey, 'Color', navy, 'EdgeColor', blue);

% ------------------ Bottom: noise on each floor (dB) ------------------
subplot(2, 1, 2);
hold on;
set(gca, 'Color', cardNavy, 'XColor', grey, 'YColor', grey, 'Box', 'off', 'FontSize', 10);
for f = 1:numFloors
    plot(hours, dataset.floors(f).noise_db, '-o', 'LineWidth', 1.9, 'MarkerSize', 4, 'Color', lineColors(f, :));
end
yline(45, '--', '45 dB Quiet', 'Color', green, 'LineWidth', 1.1, 'LabelHorizontalAlignment', 'left', 'FontSize', 9);
yline(60, '--', '60 dB Social', 'Color', lightRed, 'LineWidth', 1.1, 'LabelHorizontalAlignment', 'left', 'FontSize', 9);
xlim([hours(1) - 0.5, hours(end) + 0.5]);
ylim([30, 70]);
xticks(hours);
xticklabels(xLabels);
ylabel('Noise (dB Leq)', 'Color', grey, 'FontWeight', 'bold');
title('ACOUSTIC LEVEL BY FLOOR (dB Leq)', 'Color', white, 'FontSize', 11);
grid on;
set(gca, 'GridColor', blue, 'GridAlpha', 0.16);
legend(legendNames, 'Location', 'eastoutside', 'TextColor', grey, 'Color', navy, 'EdgeColor', blue);

savePicture(fig, fullfile(outputDir, 'slc_all_floors_peak_hours'), navy);
if ~showFigures
    close(fig);
end
end


function savePicture(fig, pathWithoutExtension, backgroundColor)
% Save the figure as a PNG and an SVG file.
pngFile = [pathWithoutExtension, '.png'];
svgFile = [pathWithoutExtension, '.svg'];

if exist('exportgraphics', 'file')
    exportgraphics(fig, pngFile, 'Resolution', 200, 'BackgroundColor', backgroundColor);
else
    print(fig, pngFile, '-dpng', '-r200');   % older MATLAB versions
end

try
    print(fig, svgFile, '-dsvg');
catch
    % Some computers without a display cannot make SVG files. That is OK.
end
end


function color = noiseColor(db, green, gold, lightRed)
% Green when quiet (under 45), gold for chatter (45 to 60), red when loud.
if db < 45
    color = green;
elseif db <= 60
    color = gold;
else
    color = lightRed;
end
end


function label = hourLabel(h, longStyle)
% Turn an hour (0 to 23) into text.
%   longStyle = false  ->  '7a', '12p'
%   longStyle = true   ->  '7 AM', '12 PM'
h = mod(round(h), 24);

if h >= 12
    amPm = 'PM';
else
    amPm = 'AM';
end

h12 = mod(h, 12);
if h12 == 0
    h12 = 12;
end

if longStyle
    label = sprintf('%d %s', h12, amPm);
else
    label = sprintf('%d%s', h12, lower(amPm(1)));
end
end
