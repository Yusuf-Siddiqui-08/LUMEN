function result = run_lumen_peak_hours(dataFile, showFigures)
% run_lumen_peak_hours  lumen peak hours analysis all in one file
%
%   run_lumen_peak_hours()                 use default data file
%   run_lumen_peak_hours('my.csv', true)   use my.csv and show graphs
%
%   1 load snapshot log (csv or sqlite db)
%   2 work out typical weekday 7am to 11pm for every floor
%   3 save web/src/data/peakHours.json for website
%   4 save graphs in matlab/output/

% no file given so pick default later
if nargin < 1
    dataFile = '';
end
% dont pop up graphs unless asked
if nargin < 2
    showFigures = false;
end

matlabFolder = fileparts(mfilename('fullpath'));   % folder this file lives in
repoFolder = fileparts(matlabFolder);              % one folder up is repo root
outputFolder = fullfile(matlabFolder, 'output');   % graphs go here
cfg = jsondecode(fileread(fullfile(repoFolder, 'server', 'config', 'floors.json')));   % floor list seats and timezone
hours = 7:23;                                      % hours we care about 7am to 11pm

%% 1 load the data
[tbl, dataFile, source] = loadData(repoFolder, dataFile);   % read the log into a table
fprintf('Loaded %d rows from %s (%s)\n', height(tbl), dataFile, source);   % say what got loaded

% times saved in utc like 2026-11-16T10:30Z
% first 16 chars is date plus hour and minute
times = datetime(extractBefore(tbl.minute, 17), 'InputFormat', 'yyyy-MM-dd''T''HH:mm', 'TimeZone', 'UTC');
times.TimeZone = cfg.timezone;   % switch utc to local toronto time

% keep rows that are weekday in our hours sensor not broken and floor is real
keep = ~isnat(times) & ~isweekend(times) & ismember(hour(times), hours) ...
     & tbl.stale == 0 & ~isnan(tbl.on_floor) & ismember(tbl.floor, [cfg.floors.floor]);
tbl = tbl(keep, :);              % throw away everything else
tblHour = hour(times(keep));     % local hour for each row we kept
% nothing left means nothing to work out so stop
if height(tbl) == 0
    error('No usable weekday rows between %d:00 and %d:00 (%s).', hours(1), hours(end), cfg.timezone);
end

%% 2 work out each floor
numFloors = length(cfg.floors);                  % how many floors
allFloors = containers.Map();                    % key "8" gives results for floor 8 etc
allPercent = zeros(numFloors, length(hours));    % % full per floor per hour for overview graph
allNoise = zeros(numFloors, length(hours));      % noise per floor per hour for overview graph
summary = zeros(numFloors, 11);                  % one row per floor for the table we print

for i = 1:numFloors
    floorNum = cfg.floors(i).floor;        % floor number like 8
    capacity = cfg.floors(i).capacity;     % seats on that floor
    people = NaN(1, length(hours));        % start empty nan means no data yet
    noise = NaN(1, length(hours));

    for h = 1:length(hours)
        rows = tbl.floor == floorNum & tblHour == hours(h);   % rows for this floor and hour
        if any(rows)
            % avg people but never below 0 or above seat count
            seated = min(max(tbl.on_floor(rows), 0), capacity);
            people(h) = round(mean(seated));

            % noise readings for this hour skip silly ones under 20 or over 110
            db = tbl.noise_db(rows);
            db = db(db >= 20 & db <= 110);
            if ~isempty(db)
                % energy avg called leq cant just avg db because its a log scale
                noise(h) = round(10 * log10(mean(10 .^ (db / 10))), 1);
            end
        end
    end

    % warn if some hours had no data
    if any(isnan(people))
        warning('Floor %d is missing people data for %d hour(s). Filling the gaps.', floorNum, sum(isnan(people)));
    end
    if any(isnan(noise))
        warning('Floor %d is missing noise data for %d hour(s). Filling the gaps.', floorNum, sum(isnan(noise)));
    end
    % no data at all then use 0 people and 45 db
    if all(isnan(people))
        people(:) = 0;
    end
    if all(isnan(noise))
        noise(:) = 45;
    end
    % fill gaps by drawing a straight line between neighbours ends copy nearest
    people = round(fillmissing(people, 'linear', 'EndValues', 'nearest'));
    noise = round(fillmissing(noise, 'linear', 'EndValues', 'nearest'), 1);

    [peakPeople, p] = max(people);    % busiest hour and how many people
    [quietDb, q] = min(noise);        % quietest hour
    [loudDb, l] = max(noise);         % loudest hour
    peakPercent = round(100 * peakPeople / capacity, 1);   % how full at the busiest hour

    % does noise go up with people fit a straight line to check
    r2 = 0;      % stays 0 if we cant fit
    slope = 0;
    % need at least 2 different values or the fit makes no sense
    if length(unique(people)) > 1 && length(unique(noise)) > 1
        R = corrcoef(people, noise);         % correlation between people and noise
        r2 = round(R(1, 2)^2, 3);            % r squared 1 means perfect line 0 means no link
        lineFit = polyfit(people, noise, 1); % best straight line
        slope = round(lineFit(1), 3);        % extra db per extra person
    end

    % pack this floors numbers in the names the website wants
    stats.trend_people = round(movmean(people, 3), 1);    % 3 hour moving avg
    stats.trend_noise_db = round(movmean(noise, 3), 1);   % same for noise
    stats.peak_hour = hours(p);
    stats.peak_people = peakPeople;
    stats.peak_utilization_pct = peakPercent;
    stats.quietest_hour = hours(q);
    stats.quietest_db = quietDb;
    stats.loudest_hour = hours(l);
    stats.loudest_db = loudDb;
    stats.traffic_noise_r2 = r2;
    stats.noise_slope_db_per_person = slope;

    allFloors(num2str(floorNum)) = struct('people', people, 'noise_db', noise, 'matlab', stats);   % save under "8" etc
    allPercent(i, :) = 100 * people / capacity;   % for overview graph
    allNoise(i, :) = noise;                       % for overview graph
    summary(i, :) = [floorNum, capacity, hours(p), peakPeople, peakPercent, ...
                     hours(q), quietDb, hours(l), loudDb, r2, slope];   % one row for printed table

    plotFloor(floorNum, capacity, hours, people, noise, stats, outputFolder, showFigures);   % draw this floors graphs
end

% print summary table in command window
disp(array2table(summary, 'VariableNames', {'floor', 'capacity', 'peak_hour', 'peak_people', ...
    'peak_pct', 'quietest_hour', 'quietest_db', 'loudest_hour', 'loudest_db', 'r2', 'slope'}));

%% 3 save json file for website
result.source = source;   % sample or measured
if strcmp(source, 'measured')
    result.description = 'Typical weekday, measured sensor averages computed via MATLAB';
else
    result.description = 'Typical weekday, sample sensor snapshot averages computed via MATLAB';
end
% info about how the numbers were made
result.pipeline.engine = 'MATLAB';
result.pipeline.script = 'matlab/run_lumen_peak_hours.m';
result.pipeline.timezone = cfg.timezone;
result.pipeline.sample_count = height(tbl);   % how many rows got used
result.pipeline.people_method = 'hourly weekday mean occupancy clamped to [0, capacity]';
result.pipeline.noise_method = 'energetic Leq mean 10*log10(mean(10^(dB/10)))';
result.pipeline.trend_method = '3-hour centered moving mean via MATLAB movmean(x, 3)';
result.hours = hours;
result.floors = allFloors;   % map turns into {"2": ..., "8": ...} in json

jsonFile = fullfile(repoFolder, 'web', 'src', 'data', 'peakHours.json');   % where website reads it
fid = fopen(jsonFile, 'w');                                     % open file for writing
fprintf(fid, '%s\n', jsonencode(result, 'PrettyPrint', true));  % turn struct into json text and write
fclose(fid);                                                    % done close it
fprintf('Saved %s\n', jsonFile);

%% 4 overview graph all floors together
% legend names like floor 8
names = cell(1, numFloors);
for i = 1:numFloors
    names{i} = sprintf('Floor %d', cfg.floors(i).floor);
end
fig = figure('Visible', showFigures, 'Position', [80, 80, 1280, 680]);   % new window hidden unless asked

% top graph how full each floor is
subplot(2, 1, 1);
plot(hours, allPercent, '-o', 'LineWidth', 1.5);   % each row is one floor so one line per floor
yline(100, 'r--', '100% Full');                    % full line
title('How full each floor is (% of seats taken)');
ylabel('Occupancy (%)');
legend(names, 'Location', 'eastoutside');          % legend on right
grid on;

% bottom graph noise on each floor
subplot(2, 1, 2);
plot(hours, allNoise, '-o', 'LineWidth', 1.5);
yline(45, 'g--', '45 dB Quiet');    % under this is quiet
yline(60, 'r--', '60 dB Social');   % over this is social
title('Noise on each floor (dB)');
xlabel('Hour of day');
ylabel('Noise (dB)');
legend(names, 'Location', 'eastoutside');
grid on;
saveGraph(fig, outputFolder, 'slc_all_floors_peak_hours', showFigures);   % save png and svg
fprintf('Saved graphs in %s\n', outputFolder);
end


function [tbl, dataFile, source] = loadData(repoFolder, dataFile)
% pick a data file if none given then read it into a table

% no file given try these in order first one that exists wins
if isempty(dataFile)
    choices = {fullfile(repoFolder, 'server', 'data', 'lumen.db'), ...       % real sensor db
               fullfile(repoFolder, 'matlab', 'snapshots.csv'), ...          % real data as csv
               fullfile(repoFolder, 'matlab', 'sample_snapshots.csv')};      % made up sample data
    for k = 1:length(choices)
        if isfile(choices{k})
            dataFile = choices{k};
            break;   % found one stop looking
        end
    end
end
if ~isfile(dataFile)
    error('No snapshot file found.');
end

% file name has sample or sim in it then its made up data
[~, name, ext] = fileparts(dataFile);
if contains(lower(name), 'sample') || contains(lower(name), 'sim')
    source = 'sample';
else
    source = 'measured';
end

columns = {'minute', 'floor', 'on_floor', 'seats_free', 'capacity', 'noise_db', 'stale'};   % columns we need
query = 'SELECT minute, floor, on_floor, seats_free, capacity, noise_db, stale FROM snapshots';   % sql to get them
tbl = [];   % empty means not read yet

if strcmpi(ext, '.csv')
    tbl = readCsv(dataFile);   % csv easy just read it
elseif ~ismember(lower(ext), {'.db', '.sqlite', '.sqlite3'})
    error('Unsupported file type "%s". Use .csv, .db or .sqlite.', ext);   % not csv not db give up
elseif exist('sqlite', 'file')
    % database toolbox installed so read db directly
    try
        conn = sqlite(dataFile, 'readonly');   % open db read only
        tbl = fetch(conn, query);              % run the sql
        close(conn);
        % older matlab gives a cell array turn it into a table
        if iscell(tbl)
            tbl = cell2table(tbl, 'VariableNames', columns);
        end
    catch err
        warning('sqlite() failed (%s). Trying the sqlite3 tool instead.', err.message);
        tbl = [];   % failed so try sqlite3 below
    end
end

% db but no toolbox or toolbox failed use sqlite3 command line tool
if isempty(tbl) && ~strcmpi(ext, '.csv')
    % never send weird characters to the shell
    if any(ismember(dataFile, ['"`$;&|', newline, char(13)]))
        error('The file path has special characters, so it will not be passed to sqlite3: %s', dataFile);
    end
    tempCsv = [tempname, '.csv'];   % temp file name
    % sqlite3 dumps the table to the temp csv
    if system(sprintf('sqlite3 -header -csv "%s" "%s" > "%s"', dataFile, query, tempCsv)) ~= 0
        error('Could not read %s. Run "npm run export:snapshots" to make a CSV instead.', dataFile);
    end
    tbl = readCsv(tempCsv);   % read the temp csv
    delete(tempCsv);          % clean up
end

tbl.minute = string(tbl.minute);   % time column as text
% number columns as normal doubles db can give ints also errors if a column is missing
for c = 2:length(columns)
    tbl.(columns{c}) = double(tbl.(columns{c}));
end
end


function tbl = readCsv(csvFile)
% read a csv keep minute column as text so matlab doesnt guess the date
opts = detectImportOptions(csvFile);
opts = setvartype(opts, 'minute', 'string');
tbl = readtable(csvFile, opts);
end


function plotFloor(floorNum, capacity, hours, people, noise, stats, outputFolder, showFigures)
% two graphs side by side for one floor foot traffic and noise
green = [0.24, 0.86, 0.59];
gold = [0.96, 0.71, 0.00];
red = [0.95, 0.37, 0.37];

fig = figure('Visible', showFigures, 'Position', [60, 80, 1280, 500]);   % new window hidden unless asked
sgtitle(sprintf('SLC Floor %d - Typical Weekday Peak Hours', floorNum));  % big title on top

% ---- left graph foot traffic one bar per hour ----
subplot(1, 2, 1);
hold on;   % keep adding stuff dont wipe
for h = 1:length(hours)
    freeSeats = capacity - people(h);   % seats left this hour
    % green 10 plus free gold under 10 red full
    if freeSeats >= 10
        barColor = green;
    elseif freeSeats > 0
        barColor = gold;
    else
        barColor = red;
    end
    bar(hours(h), people(h), 0.7, 'FaceColor', barColor);   % draw this one bar
end
plot(hours, stats.trend_people, 'k--', 'LineWidth', 1.5);    % 3 hour trend dashed
yline(capacity, 'b--', sprintf('Capacity (%d)', capacity));  % seat count line
% peak label just above busiest bar
text(stats.peak_hour, stats.peak_people + 2, sprintf('Peak, %d', stats.peak_people), ...
    'HorizontalAlignment', 'center', 'FontWeight', 'bold');
ylim([0, capacity * 1.15]);   % bit of room on top
title(sprintf('Foot traffic - busiest at %d:00 (%d of %d seats)', ...
    stats.peak_hour, stats.peak_people, capacity));
xlabel('Hour of day');
ylabel('People on floor');
grid on;

% ---- right graph noise line over coloured bands ----
subplot(1, 2, 2);
hold on;
yLow = 25;                         % bottom of y axis
yHigh = max(65, max(noise) + 5);   % top of y axis at least 65
x = [hours(1), hours(end), hours(end), hours(1)];   % band corners left to right
fill(x, [yLow, yLow, 45, 45], green, 'FaceAlpha', 0.15, 'EdgeColor', 'none');   % green band quiet under 45
fill(x, [45, 45, 60, 60], gold, 'FaceAlpha', 0.15, 'EdgeColor', 'none');        % gold band chatter 45 to 60
fill(x, [60, 60, yHigh, yHigh], red, 'FaceAlpha', 0.15, 'EdgeColor', 'none');   % red band social over 60
plot(hours, stats.trend_noise_db, 'k:', 'LineWidth', 1.5);   % 3 hour trend dotted
plot(hours, noise, 'b-o', 'LineWidth', 2);                   % main noise line
plot(stats.quietest_hour, stats.quietest_db, 'ko', 'MarkerSize', 12, 'LineWidth', 2);   % circle the quietest hour
% quietest label just above the circle
text(stats.quietest_hour, stats.quietest_db + 2, sprintf('Quietest, %.1f dB', stats.quietest_db), ...
    'HorizontalAlignment', 'center', 'FontWeight', 'bold');
ylim([yLow, yHigh]);
title(sprintf('Noise - quietest at %d:00 (%.1f dB), R^2 = %.2f, +%.2f dB per person', ...
    stats.quietest_hour, stats.quietest_db, stats.traffic_noise_r2, stats.noise_slope_db_per_person));
xlabel('Hour of day');
ylabel('Noise (dB)');
grid on;

saveGraph(fig, outputFolder, sprintf('floor_%d_peak_hours', floorNum), showFigures);   % save png and svg
end


function saveGraph(fig, outputFolder, name, showFigures)
% save figure as png and svg then close it unless we want to see it
if ~isfolder(outputFolder)
    mkdir(outputFolder);   % make output folder if missing
end
print(fig, fullfile(outputFolder, [name, '.png']), '-dpng', '-r200');   % png at 200 dpi
% some computers with no screen cant make svg thats fine
try
    print(fig, fullfile(outputFolder, [name, '.svg']), '-dsvg');
catch
end
% close it so we dont end up with loads of windows
if ~showFigures
    close(fig);
end
end
