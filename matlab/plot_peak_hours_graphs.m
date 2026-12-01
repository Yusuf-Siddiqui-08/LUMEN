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
