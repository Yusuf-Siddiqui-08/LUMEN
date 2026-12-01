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
