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

if nargin < 1
    inputPath = '';
end
if nargin < 2
    showFigures = false;
end

% Folders
matlabFolder = fileparts(mfilename('fullpath'));
repoFolder = fileparts(matlabFolder);
addpath(matlabFolder);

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
