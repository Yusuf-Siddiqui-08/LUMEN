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
