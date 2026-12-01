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

    plotFloor(floorNum, capacity, hours, people, noise, stats, source, outputFolder, showFigures);   % draw this floors graphs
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
c = colors();   % lumen colours
% legend names like floor 8 (62 seats)
names = cell(1, numFloors);
for i = 1:numFloors
    names{i} = sprintf('Floor %d (%d seats)', cfg.floors(i).floor, cfg.floors(i).capacity);
end
% navy window invert hardcopy off keeps navy when saving
fig = figure('Name', 'LUMEN SLC Floors 2-8 - Typical Weekday Overview (MATLAB)', 'Color', c.navy, ...
             'InvertHardcopy', 'off', 'Visible', showFigures, 'Position', [80, 80, 1280, 680]);
sgtitle(sprintf('TMU SLC Floors 2-8 - Typical Weekday Comparison (%s)', sourceTag(source)), ...
    'Color', c.white, 'FontWeight', 'bold', 'FontSize', 14);   % big title on top
lineColors = lines(numFloors);   % one colour per floor

% top graph how full each floor is
subplot(2, 1, 1);
hold on;   % keep adding lines dont wipe
for i = 1:numFloors
    plot(hours, allPercent(i, :), '-o', 'LineWidth', 1.9, 'MarkerSize', 4, 'Color', lineColors(i, :));   % one line per floor
end
yline(100, '--', '100% Full', 'Color', c.red, 'LineWidth', 1.1, 'LabelHorizontalAlignment', 'left', 'FontSize', 9);   % full line
navyAxes(hours, 0.5, 'FOOT TRAFFIC UTILIZATION BY FLOOR (% OF SEATS TAKEN)', 'Occupancy (%)');   % navy look and labels
ylim([0, 108]);
legend(names, 'Location', 'eastoutside', 'TextColor', c.grey, 'Color', c.navy, 'EdgeColor', c.blue);   % legend on right

% bottom graph noise on each floor
subplot(2, 1, 2);
hold on;
for i = 1:numFloors
    plot(hours, allNoise(i, :), '-o', 'LineWidth', 1.9, 'MarkerSize', 4, 'Color', lineColors(i, :));
end
yline(45, '--', '45 dB Quiet', 'Color', c.green, 'LineWidth', 1.1, 'LabelHorizontalAlignment', 'left', 'FontSize', 9);     % under this is quiet
yline(60, '--', '60 dB Social', 'Color', c.lightRed, 'LineWidth', 1.1, 'LabelHorizontalAlignment', 'left', 'FontSize', 9); % over this is social
navyAxes(hours, 0.5, 'ACOUSTIC LEVEL BY FLOOR (dB Leq)', 'Noise (dB Leq)');
ylim([30, 70]);
legend(names, 'Location', 'eastoutside', 'TextColor', c.grey, 'Color', c.navy, 'EdgeColor', c.blue);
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


function plotFloor(floorNum, capacity, hours, people, noise, stats, source, outputFolder, showFigures)
% two graphs side by side for one floor foot traffic and noise
c = colors();
% navy window invert hardcopy off keeps navy when saving
fig = figure('Name', sprintf('LUMEN Floor %d - Peak Hours (MATLAB)', floorNum), 'Color', c.navy, ...
             'InvertHardcopy', 'off', 'Visible', showFigures, 'Position', [60, 80, 1280, 500]);
sgtitle(sprintf('SLC Floor %d - Typical Weekday Peak Hours (%s)', floorNum, sourceTag(source)), ...
    'Color', c.white, 'FontWeight', 'bold', 'FontSize', 14);   % big title on top

% ---- left graph foot traffic one bar per hour ----
subplot(1, 2, 1);
hold on;   % keep adding stuff dont wipe
for h = 1:length(hours)
    freeSeats = capacity - people(h);   % seats left this hour
    % green 10 plus free gold under 10 red full
    if freeSeats >= 10
        barColor = c.green;
    elseif freeSeats > 0
        barColor = c.gold;
    else
        barColor = c.red;
    end
    bar(hours(h), people(h), 0.68, 'FaceColor', barColor, 'EdgeColor', 'none');   % draw this one bar
end
bar(stats.peak_hour, stats.peak_people, 0.68, 'FaceColor', 'none', 'EdgeColor', c.white, 'LineWidth', 1.8);   % white outline on busiest bar
yline(capacity, '--', sprintf('Capacity (%d)', capacity), 'Color', c.blue, 'LineWidth', 1.2, ...
    'LabelHorizontalAlignment', 'left', 'LabelVerticalAlignment', 'bottom', 'FontSize', 9);   % seat count line
trend = plot(hours, stats.trend_people, '--', 'Color', c.white, 'LineWidth', 1.7);   % 3 hour trend dashed

yTop = max([capacity, people, 1]);   % tallest thing on graph
% peak label just above busiest bar but not off the top
text(stats.peak_hour, min(yTop * 1.08, stats.peak_people + max(1.8, yTop * 0.045)), ...
    sprintf('Peak, %d', stats.peak_people), 'Color', c.white, 'FontWeight', 'bold', ...
    'FontSize', 10, 'HorizontalAlignment', 'center');

navyAxes(hours, 0.7, sprintf('FOOT TRAFFIC BY HOUR - Busiest ~%s (%d of %d seats)', ...
    hourLabel(stats.peak_hour, true), stats.peak_people, capacity), 'People on floor');   % navy look and labels
ylim([0, ceil(yTop * 1.14)]);   % bit of room on top

% invisible shapes only so legend shows the 3 bar colours
keyGreen = fill(NaN, NaN, c.green, 'EdgeColor', 'none');
keyGold = fill(NaN, NaN, c.gold, 'EdgeColor', 'none');
keyRed = fill(NaN, NaN, c.red, 'EdgeColor', 'none');
legend([keyGreen, keyGold, keyRed, trend], ...
    {'10+ free', 'Under 10 free', sprintf('Full (%d)', capacity), '3-hr trend (movmean)'}, ...
    'Location', 'northeast', 'TextColor', c.grey, 'Color', c.navy, 'EdgeColor', c.blue, 'FontSize', 8.5);

% ---- right graph noise line over coloured bands ----
subplot(1, 2, 2);
hold on;
yLow = max(25, min(40, floor((min(noise) - 6) / 5) * 5));   % bottom of y axis rounded to 5 between 25 and 40
yHigh = max(65, ceil((max(noise) + 4) / 5) * 5);            % top of y axis rounded to 5 at least 65
x = [hours(1) - 0.6, hours(end) + 0.6, hours(end) + 0.6, hours(1) - 0.6];   % band corners left to right
fill(x, [yLow, yLow, 45, 45], c.green, 'FaceAlpha', 0.10, 'EdgeColor', 'none');   % green band quiet under 45
fill(x, [45, 45, 60, 60], c.gold, 'FaceAlpha', 0.09, 'EdgeColor', 'none');        % gold band chatter 45 to 60
fill(x, [60, 60, yHigh, yHigh], c.red, 'FaceAlpha', 0.10, 'EdgeColor', 'none');   % red band social over 60
yline(45, '--', '45 dB Quiet', 'Color', c.green, 'LineWidth', 1.2, ...
    'LabelHorizontalAlignment', 'left', 'LabelVerticalAlignment', 'bottom', 'FontSize', 8.5);
yline(60, '--', '60 dB Social', 'Color', c.lightRed, 'LineWidth', 1.2, ...
    'LabelHorizontalAlignment', 'left', 'LabelVerticalAlignment', 'bottom', 'FontSize', 8.5);

trend = plot(hours, stats.trend_noise_db, ':', 'Color', c.white, 'LineWidth', 1.7);   % 3 hour trend dotted
noiseLine = plot(hours, noise, '-', 'Color', c.blue, 'LineWidth', 2.4);              % main noise line

% dot on every hour green under 45 gold up to 60 red above
% quietest hour gets a bigger dot with white edge
for h = 1:length(hours)
    if noise(h) < 45
        dotColor = c.green;
    elseif noise(h) <= 60
        dotColor = c.gold;
    else
        dotColor = c.lightRed;
    end
    if hours(h) == stats.quietest_hour
        scatter(hours(h), noise(h), 95, dotColor, 'filled', 'MarkerEdgeColor', c.white, 'LineWidth', 1.8);   % big dot
    else
        scatter(hours(h), noise(h), 40, dotColor, 'filled', 'MarkerEdgeColor', c.card, 'LineWidth', 1.0);    % normal dot
    end
end

labelY = stats.quietest_db + 2.2;   % quietest label just above the dot
% too close to the top then put it below
if labelY > yHigh - 2
    labelY = stats.quietest_db - 2.6;
end
text(stats.quietest_hour, labelY, sprintf('Quietest, %.1f dB', stats.quietest_db), 'Color', c.white, ...
    'FontWeight', 'bold', 'FontSize', 10, 'HorizontalAlignment', 'center');

navyAxes(hours, 0.6, sprintf('NOISE BY HOUR - Quietest ~%s (%.1f dB) | R^2 = %.2f', ...
    hourLabel(stats.quietest_hour, true), stats.quietest_db, stats.traffic_noise_r2), 'Noise level (dB Leq)');
ylim([yLow, yHigh]);
legend([noiseLine, trend], ...
    {'Hourly Leq (dB)', sprintf('3-hr trend (+%.2f dB/person)', stats.noise_slope_db_per_person)}, ...
    'Location', 'northeast', 'TextColor', c.grey, 'Color', c.navy, 'EdgeColor', c.blue, 'FontSize', 8.5);

saveGraph(fig, outputFolder, sprintf('floor_%d_peak_hours', floorNum), showFigures);   % save png and svg
end


function navyAxes(hours, xPad, titleText, yText)
% give current graph the dark navy lumen look hour labels and a title
c = colors();
% navy graph area grey axes faint blue grid
set(gca, 'Color', c.card, 'XColor', c.grey, 'YColor', c.grey, 'Box', 'off', ...
    'TickDir', 'out', 'LineWidth', 1.0, 'FontSize', 10, 'GridColor', c.blue, 'GridAlpha', 0.16);
grid on;
% x labels like 7a 8a 12p
labels = cell(1, length(hours));
for h = 1:length(hours)
    labels{h} = hourLabel(hours(h), false);
end
xlim([hours(1) - xPad, hours(end) + xPad]);   % little gap on both sides
xticks(hours);                                % one tick per hour
xticklabels(labels);
ylabel(yText, 'Color', c.grey, 'FontWeight', 'bold');
title(titleText, 'Color', c.white, 'FontSize', 11, 'FontWeight', 'bold');
end


function c = colors()
% lumen colours as red green blue from 0 to 1
c.navy = [0.043, 0.106, 0.227];       % page background #0b1b3a
c.card = [0.075, 0.161, 0.322];       % graph background #132952
c.blue = [0.459, 0.678, 0.918];       % #75adea
c.green = [0.239, 0.859, 0.588];      % #3ddb96
c.gold = [0.957, 0.714, 0.004];       % #f4b601
c.red = [0.949, 0.369, 0.369];        % #f25e5e
c.lightRed = [1.000, 0.561, 0.541];   % #ff8f8a
c.grey = [0.788, 0.839, 0.933];       % #c9d6ee
c.white = [1, 1, 1];
end


function tag = sourceTag(source)
% text saying if graphs use measured or sample data
tag = ['Typical weekday | ', source, ' (MATLAB)'];
end


function label = hourLabel(h, longStyle)
% 13 becomes 1p short or 1 pm long
if h >= 12
    amPm = 'PM';   % noon or later
else
    amPm = 'AM';
end
h12 = mod(h, 12);   % 24 hour to 12 hour
% 0 means 12 like midnight or noon
if h12 == 0
    h12 = 12;
end
if longStyle
    label = sprintf('%d %s', h12, amPm);              % 1 pm
else
    label = sprintf('%d%s', h12, lower(amPm(1)));     % 1p
end
end


function saveGraph(fig, outputFolder, name, showFigures)
% save figure as png and svg then close it unless we want to see it
if ~isfolder(outputFolder)
    mkdir(outputFolder);   % make output folder if missing
end
c = colors();
pngFile = fullfile(outputFolder, [name, '.png']);
% newer matlab has exportgraphics keep the navy background
if exist('exportgraphics', 'file')
    exportgraphics(fig, pngFile, 'Resolution', 200, 'BackgroundColor', c.navy);
else
    print(fig, pngFile, '-dpng', '-r200');   % older matlab
end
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
