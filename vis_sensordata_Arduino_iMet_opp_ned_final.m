clear;
clc;
close all;

%% INNSTILLINGER - 
% Gjelder Arduino-filer. iMet bruker alltid sine egne T-, RH- og P-kolonner.
temperatureSensors = ["SHT35", "BME280"];
humiditySensors    = ["SHT35", "BME280"];
pressureSensors    = "BMP388";
requireAllSelectedSensors = true;

% Forutsetter at sensoren står på bakken i de første sekundene av HVER fil.
groundReferenceSeconds = 20;
minimumGroundSamples = 5;
takeoffElevationM = 0;   % 0 = høyde relativt til bakken ved start

verticalBinSizeM = 2;
minimumSamplesPerBin = 2;  % Arduino: 4 Hz
minimumSamplesPerBinImet = 1;  % iMet: ca. 1 Hz, faerre punkt i hver 2 m-bin
minimumProfileHeightRangeM = 5;

% Samme trykkfilter som i originalscriptet: lokal median for hver sensor.
pressureTolerancePa = 100;
pressureWindowSeconds = 5;
minimumLocalSamples = 3;

% iMet-eksportene har komprimert COM Elapse (overføringstid).
% Bruk i stedet målenummer ved ca. 1 måling/sekund.
imetSamplesPerSecond = 1;

%% VELG EN ELLER FLERE ARDUINO-/iMET-FILER
[fileNames, folderName] = uigetfile( ...
    {'*.csv;*.CSV', 'CSV-filer (*.csv, *.CSV)'}, ...
    'Velg én eller flere Arduino- eller iMet-filer', ...
    'MultiSelect', 'on');
if isequal(fileNames, 0)
    disp('Ingen filer valgt.');
    return;
end
if ischar(fileNames) || isstring(fileNames)
    fileNames = cellstr(fileNames);
end

allResults = {};
methodNames = {'Trinnvis høyde', 'pres2height'};

for fileNr = 1:numel(fileNames)
    fileName = fileNames{fileNr};
    filePath = fullfile(folderName, fileName);
    [~, baseName] = fileparts(fileName);
    fprintf('\n========== FIL %d/%d: %s ==========\n', fileNr, numel(fileNames), fileName);

    try
        d = readSensorFile(filePath, temperatureSensors, humiditySensors, ...
            pressureSensors, requireAllSelectedSensors, ...
            pressureWindowSeconds, pressureTolerancePa, ...
            minimumLocalSamples, imetSamplesPerSecond);

        n = numel(d.t);
        good = isfinite(d.T) & d.T >= -40 & d.T <= 50 & ...
               isfinite(d.RH) & d.RH >= 0 & d.RH <= 100 & ...
               isfinite(d.P) & d.P >= 300 & d.P <= 1250;
        if nnz(good) < 5
            warning('%s: For få gyldige målinger.', fileName);
            continue;
        end

                %% VELG START, TOPP OG SLUTT FØR HØYDEKALIBRERING

        figRaw = figure('Color', 'white', ...
            'Name', ['Rådata: ' fileName], ...
            'NumberTitle', 'off', ...
            'Position', [100 75 1100 780]);

        layRaw = tiledlayout(figRaw, 4, 1, ...
            'TileSpacing', 'compact', ...
            'Padding', 'compact');

        title(layRaw, ['Rådata - ' strrep(fileName, '_', '\_')]);

        ax(1) = nexttile(layRaw);
        plot(d.t, d.rawT, 'LineWidth', 1);
        grid on;
        ylabel('Temperatur (°C)');
        legend(d.tempNames, 'Location', 'best', ...
            'Interpreter', 'none');

        ax(2) = nexttile(layRaw);
        plot(d.t, d.rawRH, 'LineWidth', 1);
        grid on;
        ylabel('RH (%)');
        legend(d.humNames, 'Location', 'best', ...
            'Interpreter', 'none');

        ax(3) = nexttile(layRaw);
        plot(d.t, d.rawP, 'LineWidth', 1);
        grid on;
        ylabel('Trykk (hPa)');
        legend(d.presNames, 'Location', 'best', ...
            'Interpreter', 'none');

        ax(4) = nexttile(layRaw);
        plot(d.t, d.rawP, 'LineWidth', 1);
        grid on;
        ylabel('Trykk (hPa)');
        xlabel('Tid siden første måling (s)');
        title(ax(4), ...
            'Velg START, TOPP og SLUTT på trykkurven');
        legend(d.presNames, 'Location', 'best', ...
            'Interpreter', 'none');

        linkaxes(ax, 'x');

        fprintf(['\n%s: Bruk zoom i figuren. Trykk på knappen når du er klar.\n' ...
                 'Klikk deretter START, TOPP og SLUTT i stigende tidsrekkefølge.\n'], ...
                 fileName);

        zoom(figRaw, 'on');

        ready = uicontrol(figRaw, ...
            'Style', 'pushbutton', ...
            'String', 'FERDIG MED ZOOM - VELG START / TOPP / SLUTT', ...
            'Units', 'normalized', ...
            'Position', [0.28 0.005 0.44 0.042], ...
            'FontWeight', 'bold', ...
            'Callback', @(~,~) uiresume(figRaw));

        uiwait(figRaw);

        if ~isgraphics(figRaw)
            warning('Figuren ble lukket. Hopper over %s.', fileName);
            continue;
        end

        if isgraphics(ready)
            delete(ready);
        end

        zoom(figRaw, 'off');
        figure(figRaw);
        axes(ax(4)); %#ok<LAXES>

        [clickedTimes, ~] = ginput(3);

        if numel(clickedTimes) ~= 3 || any(diff(clickedTimes) <= 0)
            warning('%s: Velg tre punkter i stigende tidsrekkefølge.', ...
                fileName);
            continue;
        end

        [~, idxStart] = min(abs(d.t - clickedTimes(1)));
        [~, idxTop]   = min(abs(d.t - clickedTimes(2)));
        [~, idxEnd]   = min(abs(d.t - clickedTimes(3)));

        if ~(idxStart < idxTop && idxTop < idxEnd)
            warning('%s: Start, topp og slutt må være forskjellige punkter.', ...
                fileName);
            continue;
        end

        %% BEREGN BAKKEREFERANSE ETTER VALGT STARTPUNKT

        calibrationStartTime = d.t(idxStart);
        calibrationEndTime = calibrationStartTime + groundReferenceSeconds;

        if calibrationEndTime > d.t(end)
            warning('%s: Det finnes ikke %.1f sekunder med data etter valgt startpunkt.', ...
                fileName, groundReferenceSeconds);
            continue;
        end

        groundMask = good & ...
            d.t >= calibrationStartTime & ...
            d.t < calibrationEndTime;

        if nnz(groundMask) < minimumGroundSamples
            warning('%s: Fant færre enn %d gyldige målinger i kalibreringsintervallet.', ...
                fileName, minimumGroundSamples);
            continue;
        end

        P0 = mean(d.P(groundMask));
        T0 = mean(d.T(groundMask));
        RH0 = mean(d.RH(groundMask));

        fprintf('Bakkereferanse fra %.1f til %.1f s.\n', ...
            calibrationStartTime, calibrationEndTime);

        fprintf('P0 = %.3f hPa, T0 = %.3f C, RH0 = %.2f %%\n', ...
            P0, T0, RH0);

        %% BEREGN REFRAKTIVITET

        T = d.T(good);
        RH = d.RH(good);
        P = d.P(good);
        TK = T + 273.15;

        enhancement = 1 + 1e-4 .* ...
            (7.2 + P .* (0.0320 + 5.9e-6 .* T.^2));

        es = enhancement .* 6.1121 .* exp( ...
            (18.678 - T ./ 234.5) .* T ./ (257.14 + T));

        e = (RH ./ 100) .* es;

        N = 77.6 .* P ./ TK ...
            - 5.6 .* e ./ TK ...
            + 3.75e5 .* e ./ TK.^2;

        %% METODE 1: TRINNVIS HØYDEBEREGNING

        q = 0.622 .* e ./ (P - 0.378 .* e);
        Tv = TK .* (1 + 0.61 .* q);

        TK0 = T0 + 273.15;

        enh0 = 1 + 1e-4 * ...
            (7.2 + P0 * (0.0320 + 5.9e-6 * T0^2));

        es0 = enh0 * 6.1121 * exp( ...
            (18.678 - T0 / 234.5) * T0 / (257.14 + T0));

        e0 = RH0 / 100 * es0;
        q0 = 0.622 * e0 / (P0 - 0.378 * e0);
        Tv0 = TK0 * (1 + 0.61 * q0);

        h1 = zeros(size(P));

        h1(1) = (287.05 / 9.80665) * ...
            (Tv0 + Tv(1)) / 2 * log(P0 / P(1));

        for k = 2:numel(P)
            h1(k) = h1(k-1) + (287.05 / 9.80665) * ...
                (Tv(k-1) + Tv(k)) / 2 * ...
                log(P(k-1) / P(k));
        end

        groundGood = groundMask(good);
        h1 = h1 - mean(h1(groundGood));

        %% METODE 2: PRES2HEIGHT

        h2 = pres2height(P, P0, TK, TK0, RH, RH0);
        h2 = h2 - mean(h2(groundGood));

        M1 = N + 0.157 .* (h1 + takeoffElevationM);
        M2 = N + 0.157 .* (h2 + takeoffElevationM);

        %% BEHOLD OPPRINNELIGE RADNUMRE

        fullN = NaN(n,1);
        fullN(good) = N;

        fullE = NaN(n,1);
        fullE(good) = e;

        fullH1 = NaN(n,1);
        fullH1(good) = h1;

        fullH2 = NaN(n,1);
        fullH2(good) = h2;

        fullM1 = NaN(n,1);
        fullM1(good) = M1;
        % Forskjell mellom høydeberegningsmetodene
% Positiv verdi betyr at pres2height gir større høyde.
heightDifferenceM = fullH2 - fullH1;

        fullM2 = NaN(n,1);
        fullM2(good) = M2;

        %% VIS DEN KORRIGERTE HØYDEKURVEN

        cla(ax(4));

        plot(ax(4), d.t, fullH1, '-', ...
            d.t, fullH2, '--', ...
            'LineWidth', 1.2);

        grid(ax(4), 'on');
        ylabel(ax(4), 'Relativ høyde (m)');
        xlabel(ax(4), 'Tid siden første måling (s)');
        legend(ax(4), methodNames, 'Location', 'best');
        title(ax(4), 'Korrigert høyde med valgt bakkereferanse');

        for ai = 1:numel(ax)
            xline(ax(ai), calibrationStartTime, ':k', ...
                'Kalibrering start', ...
                'HandleVisibility', 'off');

            xline(ax(ai), calibrationEndTime, ':k', ...
                'Kalibrering slutt', ...
                'HandleVisibility', 'off');

            xline(ax(ai), d.t(idxStart), '--g', ...
                'Start', ...
                'HandleVisibility', 'off');

            xline(ax(ai), d.t(idxTop), '--r', ...
                'Topp', ...
                'HandleVisibility', 'off');

            xline(ax(ai), d.t(idxEnd), '--b', ...
                'Slutt', ...
                'HandleVisibility', 'off');
        end

        exportgraphics(figRaw, ...
            fullfile(folderName, [baseName '_raadata_valgt.png']), ...
            'Resolution', 300);

        fprintf('Valgt: start %.1f s, topp %.1f s, slutt %.1f s.\n', ...
            d.t(idxStart), d.t(idxTop), d.t(idxEnd));

        %% LAGRE MÅLINGENE MED OPP-/NEDMARKERING
        phase = repmat("Utenfor", n, 1);
        phase(idxStart:idxTop) = "Opp";
        phase(idxTop+1:idxEnd) = "Ned";
       exported = table(d.t, d.T, d.RH, d.P, fullE, fullN, ...
    fullH1, fullH2, heightDifferenceM, fullM1, fullM2, good, phase, ...
    'VariableNames', {'tid_s', 'temperatur_C', 'fuktighet_prosent', ...
    'trykk_hPa', 'vanndamptrykk_hPa', 'N', ...
    'hoyde_trinnvis_m', 'hoyde_pres2height_m', ...
    'hoydeforskjell_m', 'M_trinnvis', 'M_pres2height', ...
    'gyldig', 'flyfase'});
        writetable(exported, fullfile(folderName, [baseName '_opp_ned_maaledata.csv']));

        %% SEPARATE PROFILER FOR OPPSTIGNING OG NEDSTIGNING
        % Med ca. 1 Hz kan iMet gi bare ett målepunkt i enkelte høydebin.
        % Én observasjon per bin gir mer støy i gradientene; vurder dette
        % spesielt når dM/dh tolkes i bacheloroppgaven.
        samplesRequired = minimumSamplesPerBin;
        if strcmp(d.type, 'iMet-XQ2')
            samplesRequired = minimumSamplesPerBinImet;
        end
        up = false(n,1); up(idxStart:idxTop) = true;
        down = false(n,1); down(idxTop:idxEnd) = true;
        %% SAMMENLIGNING AV HØYDEMETODENE
compareMask = (up | down) & good;
heightDifferenceUsed = heightDifferenceM(compareMask);

maxDifferenceM = max(abs(heightDifferenceUsed));
meanAbsoluteDifferenceM = mean(abs(heightDifferenceUsed));
rmseDifferenceM = sqrt(mean(heightDifferenceUsed.^2));

fprintf('\nForskjell mellom høydeberegningene:\n');
fprintf('Maksimalt absolutt avvik: %.3f m\n', maxDifferenceM);
fprintf('Gjennomsnittlig absolutt avvik: %.3f m\n', ...
    meanAbsoluteDifferenceM);
fprintf('RMSE: %.3f m\n', rmseDifferenceM);
%% GRAF FOR HØYDEFORSKJELL

figHeightDifference = figure('Color', 'white', ...
    'Name', ['Høydeforskjell: ' fileName]);

layoutDifference = tiledlayout(figHeightDifference, 2, 1, ...
    'TileSpacing', 'compact');

title(layoutDifference, ...
    ['Forskjell mellom høydeberegningene - ' fileName]);

% Høydeforskjell mot tid
axDiffTime = nexttile;
hold(axDiffTime, 'on');

plot(axDiffTime, d.t(up & good), ...
    heightDifferenceM(up & good), ...
    'b-', 'LineWidth', 1.2, 'DisplayName', 'Opp');

plot(axDiffTime, d.t(down & good), ...
    heightDifferenceM(down & good), ...
    'r-', 'LineWidth', 1.2, 'DisplayName', 'Ned');

yline(axDiffTime, 0, '--k', 'HandleVisibility', 'off');
grid(axDiffTime, 'on');
xlabel(axDiffTime, 'Tid siden første måling (s)');
ylabel(axDiffTime, ...
    '\Delta h = h_{pres2height} - h_{trinnvis} (m)');
title(axDiffTime, 'Høydeforskjell over tid');
legend(axDiffTime, 'Location', 'best');

% Høydeforskjell mot høyde
axDiffHeight = nexttile;
hold(axDiffHeight, 'on');

plot(axDiffHeight, fullH1(up & good), ...
    heightDifferenceM(up & good), ...
    'b-', 'LineWidth', 1.2, 'DisplayName', 'Opp');

plot(axDiffHeight, fullH1(down & good), ...
    heightDifferenceM(down & good), ...
    'r-', 'LineWidth', 1.2, 'DisplayName', 'Ned');

yline(axDiffHeight, 0, '--k', 'HandleVisibility', 'off');
grid(axDiffHeight, 'on');
xlabel(axDiffHeight, 'Høyde, trinnvis metode (m)');
ylabel(axDiffHeight, ...
    '\Delta h = h_{pres2height} - h_{trinnvis} (m)');
title(axDiffHeight, 'Høydeforskjell mot høyde');
legend(axDiffHeight, 'Location', 'best');

exportgraphics(figHeightDifference, ...
    fullfile(folderName, ...
    [baseName '_hoydeforskjell.png']), ...
    'Resolution', 300);
        hMethods = {fullH1, fullH2};
        profiles = cell(2,2); % rader: høydeberegning; kolonner: opp/ned
        for methodIdx = 1:2
            for legIdx = 1:2
                if legIdx == 1
                    selected = up & good;
                    legName = 'opp';
                else
                    selected = down & good;
                    legName = 'ned';
                end
                h = hMethods{methodIdx}(selected);
                nValue = fullN(selected);
                if isempty(h) || max(h) - min(h) < minimumProfileHeightRangeM
                    fprintf('%s / %s / %s: For lite høydeområde for profil.\n', ...
                        fileName, methodNames{methodIdx}, legName);
                    continue;
                end
                profiles{methodIdx,legIdx} = makeRefractivityProfile(h, nValue, ...
                    takeoffElevationM, verticalBinSizeM, samplesRequired);
                if isempty(profiles{methodIdx,legIdx})
                    fprintf('%s / %s / %s: For få gyldige høydeintervaller.\n', ...
                        fileName, methodNames{methodIdx}, legName);
                    continue;
                end
                if methodIdx == 1, methodTag = 'trinnvis'; else, methodTag = 'pres2height'; end
                outName = sprintf('%s_profil_%s_%s.csv', baseName, legName, methodTag);
                writetable(profiles{methodIdx,legIdx}, fullfile(folderName, outName));
            end
        end

        %% FIGUR: OPP OG NED FOR BEGGE HØYDEMETODENE
        figProf = figure('Color', 'white', 'Name', ['Profiler: ' fileName], ...
            'Position', [90 60 1250 780]);
        layProf = tiledlayout(figProf, 2, 3, 'TileSpacing', 'compact');
        title(layProf, ['Opp/ned-profiler - ' strrep(fileName, '_', '\_')]);
        for methodIdx = 1:2
            for plotIdx = 1:3
                a = nexttile(layProf, (methodIdx-1)*3 + plotIdx);
                hold(a, 'on');
                for legIdx = 1:2
                    pr = profiles{methodIdx, legIdx};
                    if isempty(pr), continue; end
                    if plotIdx == 1
                        xv = pr.profileN; xlab = 'N (N-enheter)'; ttl = 'Refraktivitet';
                    elseif plotIdx == 2
                        xv = pr.profileM; xlab = 'M (M-enheter)'; ttl = 'Modifisert refraktivitet';
                    else
                        xv = pr.gradientMperKm; xlab = 'dM/dh (M-enheter/km)'; ttl = 'Vertikal gradient';
                    end
                    if legIdx == 1
                        clr = [0.00 0.45 0.74]; legLabel = 'Opp';
                    else
                        clr = [0.85 0.33 0.10]; legLabel = 'Ned';
                    end
                    plot(a, xv, pr.profileHeightM, 'Color', clr, ...
                        'LineWidth', 1.6, 'DisplayName', legLabel);
                end
                if plotIdx == 3
                    xline(a, 0, '--k', 'Ductinggrense', 'HandleVisibility', 'off');
                end
                grid(a, 'on');
                xlabel(a, xlab);
                ylabel(a, 'Relativ høyde (m)');
                title(a, [methodNames{methodIdx} ' - ' ttl]);
                legend(a, 'show', 'Location', 'best');
            end
        end
        exportgraphics(figProf, fullfile(folderName, [baseName '_opp_ned_profiler.png']), ...
            'Resolution', 300);

        %% HØYDE- OG M-TIDSSERIER (BEGGE METODER)
        figHeight = figure('Color','white', 'Name',['Høyde og M: ' fileName]);
        lHeight = tiledlayout(figHeight, 2, 1, 'TileSpacing', 'compact');
        title(lHeight, ['Høydeberegninger - ' strrep(fileName, '_', '\_')]);
        a = nexttile(lHeight);
        plot(d.t, fullH1, '-', d.t, fullH2, '--', 'LineWidth', 1.2);
        hold on;
        xline(d.t(idxTop), ':k', 'Topp');
        grid on; ylabel('Relativ høyde (m)');
        legend(methodNames, 'Location', 'best');
        a = nexttile(lHeight);
        plot(d.t, fullM1, '-', d.t, fullM2, '--', 'LineWidth', 1.2);
        hold on;
        xline(d.t(idxTop), ':k', 'Topp');
        grid on; ylabel('M (M-enheter)');
        xlabel('Tid siden første måling (s)');
        legend(methodNames, 'Location', 'best');
        exportgraphics(figHeight, fullfile(folderName, [baseName '_hoyde_M_tid.png']), ...
            'Resolution', 300);

        allResults{end+1} = struct('name', fileName, 'profiles', {profiles}); %#ok<SAGROW>
        fprintf('Ferdig med %s. Figurer og profiler er lagret ved CSV-filen.\n', fileName);
    catch ME
        warning('Kunne ikke behandle %s: %s', fileName, ME.message);
    end
end

%% FELLES SAMMENLIGNING DERSOM FLERE FILER BLE VALGT
% Filene trenger ikke ha synkroniserte klokker: hver profil bruker sin egen
% høyde- og tidsakse. Vær varsom ved tolkning av absolutte sensorforskjeller.
if numel(allResults) >= 2
    for methodIdx = 1:2
        figCombined = figure('Color','white', ...
            'Name', ['Sammenligning - ' methodNames{methodIdx}], ...
            'Position', [120 90 1100 760]);
        lCombined = tiledlayout(figCombined, 2, 2, 'TileSpacing', 'compact');
        title(lCombined, ['Sammenligning på tvers av filer - ' methodNames{methodIdx}]);
        for legIdx = 1:2
            for quantity = 1:2
                a = nexttile(lCombined, (legIdx-1)*2 + quantity);
                hold(a, 'on');
                for fileIdx = 1:numel(allResults)
                    pr = allResults{fileIdx}.profiles{methodIdx,legIdx};
                    if isempty(pr), continue; end
                    if quantity == 1
                        xx = pr.profileN; xlab = 'N (N-enheter)';
                    else
                        xx = pr.profileM; xlab = 'M (M-enheter)';
                    end
                    plot(a, xx, pr.profileHeightM, 'LineWidth', 1.3, ...
                        'DisplayName', allResults{fileIdx}.name);
                end
                grid(a, 'on'); xlabel(a, xlab);
                ylabel(a, 'Relativ høyde (m)');
                if legIdx == 1, legText = 'Opp'; else, legText = 'Ned'; end
                title(a, [legText ' - ' xlab]);
                legend(a, 'show', 'Interpreter', 'none', 'Location', 'best');
            end
        end
        if methodIdx == 1, methodTag = 'trinnvis'; else, methodTag = 'pres2height'; end
        exportgraphics(figCombined, fullfile(folderName, ...
            ['sammenligning_alle_filer_' methodTag '.png']), 'Resolution', 300);
    end
end
fprintf('\nFerdig. De opprettede filene ligger i samme mappe som målefilene.\n');

%% HJELPEFUNKSJONER
function d = readSensorFile(filePath, temperatureSensors, humiditySensors, ...
    pressureSensors, requireAll, pressureWindowSeconds, ...
    pressureTolerancePa, minimumLocalSamples, imetSamplesPerSecond)
    fid = fopen(filePath, 'r');
    if fid < 0, error('Kan ikke åpne filen.'); end
    firstLine = fgetl(fid);
    fclose(fid);
    if count(string(firstLine), ',') > count(string(firstLine), ';')
        delim = ',';
    else
        delim = ';';
    end
    A = readtable(filePath, 'Delimiter', delim, 'VariableNamingRule', 'preserve');
    if height(A) == 0, error('Filen er tom.'); end
    vars = string(A.Properties.VariableNames);
    n = height(A);

    if ismember("elapsed_ms", vars) && ismember("sht35_temperature_c", vars)
        d.type = 'Arduino';
        required = ["elapsed_ms", "sht35_temperature_c", "sht35_rh_percent", ...
            "bme280_temperature_c", "bme280_rh_percent", "bme280_pressure_pa", ...
            "bmp388_temperature_c", "bmp388_pressure_pa", ...
            "sht35_ok", "bme280_ok", "bmp388_ok"];
        assert(all(ismember(required, vars)), 'Arduino-filen mangler nødvendige kolonner.');
        d.t = toNumeric(A.('elapsed_ms')) / 1000;
        d.t = d.t - d.t(1);
        if any(~isfinite(d.t)) || any(diff(d.t) <= 0)
            error('Arduino-tid (elapsed_ms) må øke fra rad til rad.');
        end
        st = toNumeric(A.('sht35_temperature_c'));
        sh = toNumeric(A.('sht35_rh_percent'));
        bt = toNumeric(A.('bme280_temperature_c'));
        bh = toNumeric(A.('bme280_rh_percent'));
        bp = toNumeric(A.('bme280_pressure_pa'));
        pt = toNumeric(A.('bmp388_temperature_c'));
        pp = toNumeric(A.('bmp388_pressure_pa'));
        okS = toNumeric(A.('sht35_ok')) == 1;
        okB = toNumeric(A.('bme280_ok')) == 1;
        okP = toNumeric(A.('bmp388_ok')) == 1;

        d.rawT = [st bt pt]; d.tempNames = {'SHT35','BME280','BMP388'};
        d.rawRH = [sh bh]; d.humNames = {'SHT35','BME280'};
        d.rawP = [bp pp]/100; d.presNames = {'BME280','BMP388'};

        tVal = [st bt pt];
        tOK = [okS okB okP] & isfinite(tVal) & tVal >= -40 & tVal <= 50;
        tVal(~tOK) = NaN;
        rhVal = [sh bh];
        rhOK = [okS okB] & isfinite(rhVal) & rhVal >= 0 & rhVal <= 100;
        rhVal(~rhOK) = NaN;

        okBP = okB & isfinite(bp) & bp >= 30000 & bp <= 110000 & ...
            isfinite(bt) & bt >= -40 & bt <= 85;
        okPP = okP & isfinite(pp) & pp >= 30000 & pp <= 125000 & ...
            isfinite(pt) & pt >= -40 & pt <= 85;
        bpc = filterOwnPressure(bp, okBP, d.t, pressureWindowSeconds, ...
            pressureTolerancePa, minimumLocalSamples);
        ppc = filterOwnPressure(pp, okPP, d.t, pressureWindowSeconds, ...
            pressureTolerancePa, minimumLocalSamples);
        pVal = [bpc ppc] / 100;
        d.T = combineSelectedSensors(tVal, ["SHT35", "BME280", "BMP388"], ...
            temperatureSensors, requireAll, 'temperatur');
        d.RH = combineSelectedSensors(rhVal, ["SHT35", "BME280"], ...
            humiditySensors, requireAll, 'fuktighet');
        d.P = combineSelectedSensors(pVal, ["BME280", "BMP388"], ...
            pressureSensors, requireAll, 'trykk');
        fprintf('Arduino-valg: T=%s, RH=%s, P=%s.\n', ...
            char(strjoin(string(temperatureSensors), '+')), ...
            char(strjoin(string(humiditySensors), '+')), ...
            char(strjoin(string(pressureSensors), '+')));

    elseif all(ismember(["XQ-iMet-XQ Pressure", "XQ-iMet-XQ Air Temperature", ...
            "XQ-iMet-XQ Humidity"], vars))
        d.type = 'iMet-XQ2';
        d.t = (0:n-1)' / imetSamplesPerSecond;
        it = toNumeric(A.('XQ-iMet-XQ Air Temperature'));
        irh = toNumeric(A.('XQ-iMet-XQ Humidity'));
        ip = toNumeric(A.('XQ-iMet-XQ Pressure')); % allerede i hPa
        d.rawT = it; d.tempNames = {'iMet Air Temperature'};
        d.rawRH = irh; d.humNames = {'iMet Humidity'};
        d.rawP = ip; d.presNames = {'iMet Pressure'};
        d.T = it;
        d.RH = irh;
        okIP = isfinite(ip) & ip >= 300 & ip <= 1100;
        d.P = filterOwnPressure(ip*100, okIP, d.t, pressureWindowSeconds, ...
            pressureTolerancePa, minimumLocalSamples)/100;
        fprintf('iMet: Bruker Air Temperature, Humidity og Pressure; omtrent %.2f Hz.\n', ...
            imetSamplesPerSecond);
    else
        error('Ukjent CSV-format: forventer Arduino RUN eller iMet-XQ2.');
    end
    d.t = reshape(d.t, [], 1);
    d.T = reshape(d.T, [], 1);
    d.RH = reshape(d.RH, [], 1);
    d.P = reshape(d.P, [], 1);
end

function v = toNumeric(v)
    if isnumeric(v) || islogical(v)
        v = double(v);
    else
        v = str2double(strrep(string(v), ',', '.'));
    end
end

function filteredPressurePa = filterOwnPressure(pressurePa, physicalValid, ...
    timeSeconds, windowSeconds, tolerancePa, minimumSamples)
    localInput = pressurePa;
    localInput(~physicalValid) = NaN;
    localMedianPa = movmedian(localInput, windowSeconds, 'omitnan', ...
        'SamplePoints', timeSeconds);
    localSampleCount = movsum(double(physicalValid), windowSeconds, ...
        'SamplePoints', timeSeconds);
    passed = physicalValid & localSampleCount >= minimumSamples & ...
        isfinite(localMedianPa) & abs(pressurePa-localMedianPa) <= tolerancePa;
    filteredPressurePa = pressurePa;
    filteredPressurePa(~passed) = NaN;
end

function combined = combineSelectedSensors(values, available, selected, requireAll, quantity)
    selected = reshape(upper(strtrim(string(selected))), 1, []);
    selected(selected=="SHT") = "SHT35";
    selected(selected=="BME") = "BME280";
    selected(selected=="BMP") = "BMP388";
    if isempty(selected) || numel(unique(selected)) ~= numel(selected)
        error('Sensorvalg for %s er tomt eller har duplikater.', quantity);
    end
    [tf, idx] = ismember(selected, available);
    if ~all(tf), error('Ukjent sensorvalg for %s.', quantity); end
    subset = values(:,idx);
    combined = mean(subset, 2, 'omitnan');
    if requireAll
        combined(sum(isfinite(subset),2) ~= numel(selected)) = NaN;
    end
end

function h = pres2height(P, P0, T, T0, RH, RH0)
    % Samme funksjon og konstanter som i opprinnelig script.
    if T0(1) <= 100 && T(1) <= 100
        T = T + 273.15;
        T0 = T0 + 273.15;
    end
    R = 287.058;
    g = 9.800665;
    Tv = virtual_T(T, RH, P);
    Tv0 = virtual_T(T0, RH0, P0);
    h = log(P0 ./ P) .* R .* (Tv + Tv0) ./ (2 .* g);
end

function Tv = virtual_T(T, RH, P)
    es = saturation_vapor_pressure(T);
    vp = es .* RH ./ 100;
    Tv = T ./ (1 - (vp ./ P) .* (1 - 0.622));
end

function es = saturation_vapor_pressure(T)
    c1 = 610.78; c2 = 17.269; c3 = 273.16; c4 = 35.86;
    if all(T(:) <= 100)
        T = T + 273.15;
    end
    es = c1 .* exp(c2 .* (T - c3) ./ (T - c4)) ./ 100;
end

function profileTable = makeRefractivityProfile(heightM, refractivityN, ...
    takeoffElevationM, verticalBinSizeM, minimumSamplesPerBin)
    firstEdge = floor(min(heightM)/verticalBinSizeM)*verticalBinSizeM;
    lastEdge = ceil(max(heightM)/verticalBinSizeM)*verticalBinSizeM + verticalBinSizeM;
    edges = firstEdge:verticalBinSizeM:lastEdge;
    binNumber = discretize(heightM, edges);
    nBins = numel(edges)-1;
    inBin = ~isnan(binNumber);
    profileHeightM = accumarray(binNumber(inBin), heightM(inBin), [nBins,1], @mean, NaN);
    profileN = accumarray(binNumber(inBin), refractivityN(inBin), [nBins,1], @mean, NaN);
    samplesPerBin = accumarray(binNumber(inBin), 1, [nBins,1], @sum, 0);
    keep = samplesPerBin >= minimumSamplesPerBin & ...
        isfinite(profileHeightM) & isfinite(profileN);
    profileHeightM = profileHeightM(keep);
    profileN = profileN(keep);
    samplesPerBin = samplesPerBin(keep);
    if numel(profileHeightM) < 3
        profileTable = table();
        return;
    end
    profileM = profileN + 0.157 .* (profileHeightM + takeoffElevationM);
    gradientMperKm = gradient(profileM, profileHeightM) .* 1000;
    possibleDucting = gradientMperKm < 0;
    profileTable = table(profileHeightM, profileN, profileM, gradientMperKm, ...
        samplesPerBin, possibleDucting);
end
