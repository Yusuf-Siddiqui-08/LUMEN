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
