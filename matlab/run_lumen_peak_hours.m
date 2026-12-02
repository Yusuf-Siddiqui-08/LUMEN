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
%   5 test a kalman filter that denoises the live noise readings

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

            % noise readings for this hour skip silly ones under 20 or over 110 (design choice)
            db = tbl.noise_db(rows);
            db = db(db >= 20 & db <= 110);
            if ~isempty(db)
                % energy avg called leq cant just avg db because its a log scale
                % [S1] ISO 1996-1:2016, Acoustics: Description, measurement and assessment of environmental noise, 2016
                % [S3] U.S. FHWA, "Chapter 2: Noise measurements," Highway Construction Noise, 2017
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
    % no data at all then use 0 people and 45 db (design choice)
    if all(isnan(people))
        people(:) = 0;
    end
    if all(isnan(noise))
        noise(:) = 45;
    end
    % fill gaps by drawing a straight line between neighbours ends copy nearest
    % [S37] The MathWorks, Inc., "fillmissing: Fill missing entries," MATLAB documentation
    people = round(fillmissing(people, 'linear', 'EndValues', 'nearest'));
    noise = round(fillmissing(noise, 'linear', 'EndValues', 'nearest'), 1);

    [peakPeople, p] = max(people);    % busiest hour and how many people
    [quietDb, q] = min(noise);        % quietest hour
    [loudDb, l] = max(noise);         % loudest hour
    peakPercent = round(100 * peakPeople / capacity, 1);   % how full at the busiest hour

    % does noise go up with people fit a straight line to check
    % [S22] Encyclopaedia Britannica, "Pearson's correlation coefficient"
    % [S21] NIST/SEMATECH, "4.4.3.1 Least squares," e-Handbook of Statistical Methods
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
    % movmean shrinks the window at the ends: [S20] The MathWorks, Inc., "movmean: Moving mean," MATLAB documentation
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

%% 5 kalman filter to denoise live noise readings
% mics send a reading every 10 s and single readings jump around a lot
% a kalman filter keeps a running best guess so the screen label doesnt flicker
% the hourly Leq above still uses the raw readings because Leq needs the loud moments
% our log only has a reading every 15 min so we simulate a 10 s stream for floor 7
% floor 7 sits right on the 45 dB quiet line at noon so flicker shows up most there
% [S6] R. E. Kalman, "A new approach to linear filtering and prediction problems," 1960
% [S7] G. Welch and G. Bishop, "An introduction to the Kalman filter," 2006
i7 = find([cfg.floors.floor] == 7);                       % row for floor 7
dt = 10;                                                  % seconds between mic readings
tSec = hours(1) * 3600 : dt : hours(end) * 3600 + 3599;   % every 10 s from 7:00 to 23:59
trueDb = interp1(hours + 0.5, allNoise(i7, :), tSec / 3600, 'linear', 'extrap');   % smooth true level from hourly Leq
sigma = 3;                                                % assumed spread of one reading in dB, swap for measured value once mics are live
rng(1);                                                   % same random numbers every run
measDb = trueDb + sigma * randn(size(trueDb));            % what the mic would report
R = sigma^2;                                              % measurement noise variance
numHours = numel(tSec) * dt / 3600;                       % hours simulated

Qs = logspace(-4, 0, 25);                % process noise to try, dB^2 per reading (bigger = trusts new readings more)
rmsErr = zeros(size(Qs));                % how far the filtered value is from the true level
flipsPerHour = zeros(size(Qs));          % how often the screen label would change
t90 = zeros(size(Qs));                   % seconds to show 90% of a sudden 10 dB jump
stepIn = [zeros(1, 300), 10 * ones(1, 900)];   % test signal quiet then 10 dB louder
for k = 1:numel(Qs)
    est = kalman1d(measDb, Qs(k), R);
    rmsErr(k) = sqrt(mean((est - trueDb) .^ 2));
    flipsPerHour(k) = sum(diff(noiseBand(est)) ~= 0) / numHours;
    stepOut = kalman1d(stepIn, Qs(k), R);   % no random noise here just the jump
    j = find(stepOut(301:end) >= 9, 1);            % first reading at 90% of the jump
    if isempty(j)
        t90(k) = NaN;                              % never got there in the test window
    else
        t90(k) = j * dt;
    end
end
[~, best] = min(rmsErr);                 % pick the setting closest to the true level
estBest = kalman1d(measDb, Qs(best), R);
rawFlips = sum(diff(noiseBand(measDb)) ~= 0) / numHours;
trueFlips = sum(diff(noiseBand(trueDb)) ~= 0);
fprintf('Kalman on floor 7: best Q = %.4f dB^2, RMS error %.2f dB (raw %.2f dB)\n', ...
    Qs(best), rmsErr(best), sqrt(mean((measDb - trueDb) .^ 2)));
fprintf('Label changes per hour: raw %.1f, filtered %.2f (true level crosses a band %d times a day)\n', ...
    rawFlips, flipsPerHour(best), trueFlips);
fprintf('Time to show 90%% of a 10 dB jump: %.1f min\n', t90(best) / 60);

fig = figure('Visible', showFigures, 'Position', [60, 80, 1400, 460]);   % new window hidden unless asked
% left raw vs filtered around midday
subplot(1, 3, 1);
hold on;
win = tSec >= 10 * 3600 & tSec < 15 * 3600;    % 10:00 to 15:00
plot(tSec(win) / 3600, measDb(win), '.', 'Color', [0.75, 0.75, 0.75]);   % raw readings grey dots
plot(tSec(win) / 3600, trueDb(win), 'k--', 'LineWidth', 1.5);           % true level
plot(tSec(win) / 3600, estBest(win), 'b-', 'LineWidth', 2);             % kalman estimate
yline(45, 'g--', '45 dB Quiet');
title('Floor 7, simulated 10 s readings');
xlabel('Hour of day');
ylabel('Noise (dB)');
legend({'Raw readings', 'True level', 'Kalman estimate'}, 'Location', 'southwest');
grid on;
% middle accuracy vs setting
subplot(1, 3, 2);
semilogx(Qs, rmsErr, 'b-o', 'LineWidth', 1.5);
hold on;
semilogx(Qs(best), rmsErr(best), 'rp', 'MarkerSize', 16, 'MarkerFaceColor', 'r');   % chosen setting
title(sprintf('Error vs Q, best Q = %.4f', Qs(best)));
xlabel('Process noise Q (dB^2 per reading)');
ylabel('RMS error (dB)');
grid on;
% right flicker vs speed trade off
subplot(1, 3, 3);
loglog(Qs, flipsPerHour, 'm-o', 'LineWidth', 1.5);
hold on;
loglog(Qs, t90 / 60, 'k-s', 'LineWidth', 1.5);
loglog(Qs(best) * [1, 1], [0.1, 200], 'r--');   % chosen setting
ylim([0.1, 200]);                               % zero changes cant show on a log axis
title('Smooth vs fast');
xlabel('Process noise Q (dB^2 per reading)');
legend({'Label changes per hour', 'Minutes to 90% of a jump'}, 'Location', 'northwest');
grid on;
saveGraph(fig, outputFolder, 'floor_7_kalman_noise', showFigures);   % save png and svg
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


function est = kalman1d(z, Q, R)
% 1d kalman filter, true level does a random walk and each reading = level + noise
% Q how much the true level can move between readings, R how noisy one reading is
% [S6] R. E. Kalman, 1960; [S7] G. Welch and G. Bishop, "An introduction to the Kalman filter," 2006
est = zeros(size(z));
x = z(1);    % start at the first reading
P = R;       % and trust it as much as one reading
for k = 1:numel(z)
    P = P + Q;                  % predict, the level may have moved
    K = P / (P + R);            % kalman gain, how much to trust the new reading
    x = x + K * (z(k) - x);     % update the guess toward the reading
    P = (1 - K) * P;            % less unsure after using the reading
    est(k) = x;
end
end


function b = noiseBand(db)
% screen band 0 quiet under 45, 1 low chatter 45 to 60, 2 social over 60
% same edges as web/src/lib/noiseBands.ts (QUIET_MAX_DB, SOCIAL_MIN_DB)
% [S18] CDC, "Public health and scientific information," Noise-Induced Hearing Loss (EPA 45 dB indoor level)
% [S19] NIOSH, "Noise levels by decibels," CDC Stacks (normal conversation about 60 dB)
b = (db >= 45) + (db > 60);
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
