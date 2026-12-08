%% ENKEL_SAMMENLIGNING_2_TIL_6_FILER
% 1) Velg 2 til 6 filer TOTALT (MET/Excel som fil 1).
% 2) Raadata vises for EN fil om gangen. Zoom om du vil.
% 3) Trykk "Velg intervall", og klikk START og SLUTT i grafen.
% 4) MATLAB lager sammenligningsgrafer, avviksgrafer og resultattabell.
%    Hver RUN-fil gir 3 sensorer, hver iMet-fil gir 1 sensor.
%    Filene navngis med dato/klokkeslett slik at tidligere forsok
%    ikke overskrives.
%    I avviksberegningen beregnes middelverdien av sensorsamples
%    i ettsekundsintervaller: [MET-tid, MET-tid + 1 sekund).
%    Dermed veier RUN (4 Hz) og MET (1 Hz) riktig i statistikken.
%
% Viktig om tid: Du velger start og slutt manuelt for hver fil.
% Hvert valgt intervall flyttes til 0 sekunder for sammenligningen.
% MET- og iMet-tid hentes fra hver enhets klokke; Arduino fra elapsed_ms.
% VELG SAMME FYSISKE STARTTIDSPUNKT for instrumentene.
% Ingen ekstra UTC-korreksjon er nodvendig ved denne relative analysen.
% Intervalstartene MAA likevel velges i samme VIRKELIGE oyeblikk.
% Dersom man velger feil periode, vil resultatene bli misvisende.
%
% Krever en MATLAB-versjon med readtable(...,'VariableNamingRule','preserve').

clear; clc; close all;
tidsvinduS = 1.0; % Middel av sensorverdier i hvert 1-sekunds MET-intervall

valg = menu('Hvor mange filer vil du sammenligne (inkludert MET)?', ...
    '2 filer', '3 filer', '4 filer', '5 filer', '6 filer');
if valg == 0, return; end
antall = valg + 1; % Menyvalg 1=2 filer, ..., 5=6 filer

D = struct('navn',{},'fil',{},'klokke',{},'forlopt',{}, ...
    'utvalg',{},'t',{},'type',{},'sensorer',{});

for i = 1:antall
    if i == 1
        tekst = 'Velg MET-referansen (Excel eller CSV)';
    else
        tekst = sprintf('Velg fil nr. %d (iMet eller Arduino)',i);
    end
    [navn,mappe] = uigetfile({'*.xlsx;*.xls;*.csv;*.CSV', ...
        'Excel- og CSV-filer (*.xlsx, *.xls, *.csv)'},tekst);
    if isequal(navn,0), return; end
    fullfil = fullfile(mappe,navn);
    A = readtable(fullfil,'VariableNamingRule','preserve');
    d = lesMaalinger(A,fullfil);
    if i == 1 && numel(d.sensorer) ~= 1
        error('Velg MET-tabellen som den forste filen.');
    end
    d.utvalg = velgGrafIntervall(d,i,antall);
    if isempty(d.utvalg)
        disp('Avbrutt.'); return;
    end
    D(i) = orderfields(d,D);
end

% Alle manuelt valgte intervaller settes til t = 0 s ved sin egen start.
% Ulike klokkeslett i filene hindrer dermed ikke en sammenligning.
for i = 1:antall
    idx = D(i).utvalg;
    if all(isfinite(D(i).klokke(idx)))
        % MET og iMet: ekte maletid fra instrumentets egen klokke.
        % Bruk IKKE iMet-kolonnen COM Elapse: den er mottakstid ved eksport.
        lokalt = double(D(i).klokke(idx));
        % Handter eventuelt midnattsskifte innenfor et valgt intervall.
        for j = 2:numel(lokalt)
            if lokalt(j) < lokalt(j-1)-43200
                lokalt(j:end) = lokalt(j:end) + 86400;
            end
        end
    else
        if strcmpi(D(i).type,'iMet')
            error(['Kan ikke lese iMet-klokkeslettet i hele det valgte ', ...
                'intervallet for %s. Velg en sammenhengende maleserie.'],D(i).navn);
        end
        % Arduino: elapsed_ms / 1000. MET uten klokke: Tid_s.
        lokalt = double(D(i).forlopt(idx));
    end
    % Rett opp klokkereset i iMet-filene
if strcmpi(D(i).type, 'iMet')

    x = (1:numel(lokalt))';
    gyldig = isfinite(lokalt);

    % Finn normalt klokkeslett i valgt intervall
    normalTid = median(lokalt(gyldig));

    % Klokkeslett som avviker mer enn 1 time er ugyldige
    feilTid = ~gyldig | abs(lokalt - normalTid) > 3600;

    if any(feilTid)
        if nnz(~feilTid) < 2
            error('For faa gyldige klokkeslett i %s.', D(i).navn);
        end

        % Anslå tidspunktene mellom gyldige registreringer
        lokalt(feilTid) = interp1( ...
            x(~feilTid), lokalt(~feilTid), x(feilTid), ...
            'linear', 'extrap');

        fprintf('%s: rettet %d ugyldige klokkeslett.\n', ...
            D(i).navn, nnz(feilTid));
    end
end
    if ~all(isfinite(lokalt))
        error('Ugyldig tidskolonne i %s.',D(i).navn);
    end
    D(i).t = lokalt(:) - lokalt(1);
    sprang = diff(D(i).t);
    if any(sprang < -0.01 | sprang > 20)
        warning(['Tidsrekken for %s har et hopp eller tilbakesprang. ', ...
            'Velg en kortere, sammenhengende maleserie.'], D(i).navn);
    end
    fprintf('%s: valgt intervall %.1f til %.1f sekunder (relativ tid).\n', ...
        D(i).navn, D(i).t(1), D(i).t(end));
    for k = 1:numel(D(i).sensorer)
        D(i).sensorer(k).T = D(i).sensorer(k).T(idx);
        D(i).sensorer(k).P = D(i).sensorer(k).P(idx);
        D(i).sensorer(k).U = D(i).sensorer(k).U(idx);
    end
end

ref = D(1).sensorer(1);
tref = D(1).t;
variabler = {'T','P','U'};
navnVar = {'Temperatur (°C)','Lufttrykk (hPa)', ...
    'Relativ luftfuktighet (%)'};

figurVerdi = figure('Name','Sammenligning','Color','w','Position',[60 70 1340 820]);
figurAvvik = figure('Name','Avvik fra MET','Color','w','Position',[90 70 1340 820]);
resultater = cell(0,6);

% Hver sensor faar SAME farge i alle tre grafene, ogsaa naar
% enkelte sensorer ikke har trykk- eller fuktighetsmaalinger.
antallSensorer = sum(arrayfun(@(x)numel(x.sensorer),D(2:end)));
farger = lines(max(3,antallSensorer));
fargeOffset = zeros(1,antall);
for i = 3:antall
    fargeOffset(i) = fargeOffset(i-1) + numel(D(i-1).sensorer);
end

for p = 1:3
    felt = variabler{p};
    figure(figurVerdi); subplot(3,1,p); hold on; grid on;
    tegneSerie(tref,ref.(felt),['MET: ' D(1).navn],'k',2.0);
    ylabel(navnVar{p}); title(navnVar{p});

    figure(figurAvvik); subplot(3,1,p); hold on; grid on;
    yline(0,'k--','HandleVisibility','off');
    ylabel(['Avvik (' enhet(p) ')']);
    title(['Sensor minus MET – ' navnVar{p}]);

    for i = 2:antall
        for k = 1:numel(D(i).sensorer)
            s = D(i).sensorer(k);
            if ~any(isfinite(s.(felt))), continue; end
            farge = farger(fargeOffset(i)+k,:);
            figure(figurVerdi); subplot(3,1,p);
            tegneSerie(D(i).t,s.(felt),s.navn,farge,1.0);

            [avvik, tPar] = finnAvvik(tref,ref.(felt),D(i).t,s.(felt),tidsvinduS);
            if isempty(avvik), continue; end
            figure(figurAvvik); subplot(3,1,p);
            plot(tPar,avvik,'.-','Color',farge,'DisplayName',s.navn);
            resultater(end+1,:) = {s.navn, felt, numel(avvik), ...
                mean(avvik),mean(abs(avvik)),sqrt(mean(avvik.^2))}; %#ok<SAGROW>
        end
    end
    figure(figurVerdi); subplot(3,1,p);
    if any(isfinite(tref)) && max(tref) > min(tref)
        xlim([min(tref) max(tref)]);
    end
    legend('Location','eastoutside','Interpreter','none');
    figure(figurAvvik); subplot(3,1,p);
    if any(isfinite(tref)) && max(tref) > min(tref)
        xlim([min(tref) max(tref)]);
    end
    if numel(findobj(gca,'Type','line'))>1
        legend('Location','eastoutside','Interpreter','none');
    end
end
figure(figurVerdi); subplot(3,1,3); xlabel('Sekunder fra valgt intervallstart');
figure(figurAvvik); subplot(3,1,3); xlabel('Sekunder fra valgt intervallstart');

utmappe = fileparts(D(1).fil);
% Unngaa at en ny maaleserie overskriver grafer fra forrige analyse.
filTag = datestr(now,'yyyymmdd_HHMMSS');
if isempty(resultater)
    warning('Ingen sammenlignbare malepunkter. Kontroller at hver fil har gyldige verdier og at du har valgt en sammenhengende malingsperiode.');
else
    R = cell2table(resultater,'VariableNames', ...
        {'Sensor','Parameter','AntallPar','Middelavvik','MAE','RMSE'});
    disp('Avvik = sensor - MET. MAE = gjennomsnittlig absolutt avvik.');
    disp(R);
    writetable(R,fullfile(utmappe,['resultater_sammenligning_' filTag '.csv']));
end
saveas(figurVerdi,fullfile(utmappe,['sammenligning_grafer_' filTag '.png']));
saveas(figurAvvik,fullfile(utmappe,['avvik_grafer_' filTag '.png']));
fprintf('\nGrafer og resultater er lagret i: %s\n',utmappe);

%% HJELPEFUNKSJONER (ikke endre)
function e = enhet(p)
    switch p
        case 1, e = '°C';
        case 2, e = 'hPa';
        case 3, e = 'prosentpoeng';
    end
end

function d = lesMaalinger(A,fil)
    [~,d.navn] = fileparts(fil);
    d.fil = fil;
    N = height(A);
    d.klokke = NaN(N,1);
    d.forlopt = (0:N-1)'; % Reserve: 1 rad = 1 sekund hvis tid mangler.
    d.utvalg = [];
    d.t = [];
    v = string(A.Properties.VariableNames);

    if any(v == 'sht35_temperature_c')
        d.type = 'Arduino';
        d.forlopt = hent(A,{'elapsed_ms'})/1000;
        d.sensorer(1) = sensor(['SHT35 (' d.navn ')'], ...
            hent(A,{'sht35_temperature_c'}),NaN(N,1),hent(A,{'sht35_rh_percent'}));
        d.sensorer(2) = sensor(['BME280 (' d.navn ')'], ...
            hent(A,{'bme280_temperature_c'}),hent(A,{'bme280_pressure_pa'})/100, ...
            hent(A,{'bme280_rh_percent'}));
        d.sensorer(3) = sensor(['BMP388 (' d.navn ')'], ...
            hent(A,{'bmp388_temperature_c'}),hent(A,{'bmp388_pressure_pa'})/100,NaN(N,1));

    elseif any(v == 'XQ-iMet-XQ Air Temperature')
        d.type = 'iMet';
        % NB: iMet 'Time' er PC-tid for overforing, ikke maletid.
        % Bruk iMet-enhetens egen klokke (datoen kan vaere feil).
        d.klokke = lesKlokke(A.('XQ-iMet-XQ Time'));
        d.forlopt = hent(A,{'COM Elapse'});
        d.sensorer = sensor(['iMet (' d.navn ')'], ...
            hent(A,{'XQ-iMet-XQ Air Temperature'}), ...
            hent(A,{'XQ-iMet-XQ Pressure'}),hent(A,{'XQ-iMet-XQ Humidity'}));

    else
        d.type = 'MET/Excel';
        if any(strcmpi(v,'Tid'))
            d.klokke = lesKlokke(A.('Tid'));
        elseif any(strcmpi(v,'logger_klokkeslett'))
            d.klokke = lesKlokke(A.('logger_klokkeslett'));
        elseif any(strcmpi(v,'logger_klokkeslett_avlest'))
            d.klokke = lesKlokke(A.('logger_klokkeslett_avlest'));
        end
        if any(strcmpi(v,'Tid_s'))
            d.forlopt = hent(A,{'Tid_s'});
        elseif any(strcmpi(v,'tid_i_video_s'))
            d.forlopt = hent(A,{'tid_i_video_s'});
        end
        P = hent(A,{'P_hPa','P','Trykk','Lufttrykk','Pressure'});
        if any(isfinite(P)) && median(abs(P(isfinite(P)))) > 2000
            P = P / 100;
        end
        d.sensorer = sensor(d.navn, ...
            hent(A,{'T_C','T','Temp','Temperatur','Temperature'}),P, ...
            hent(A,{'U_prosent','U','RH','Fuktighet','Luftfuktighet','Humidity'}));
    end

    for k = 1:numel(d.sensorer)
        s = d.sensorer(k);
        s.T(s.T < -50 | s.T > 65) = NaN;
        s.P(s.P < 850 | s.P > 1100) = NaN;
        s.U(s.U < 0 | s.U > 100) = NaN;
        d.sensorer(k) = s;
    end
    if ~any(arrayfun(@(s) any(isfinite(s.T)|isfinite(s.P)|isfinite(s.U)),d.sensorer))
        error('Finner ingen gyldige T/P/U-verdier i %s.',fil);
    end
end

function s = sensor(navn,T,P,U)
    s = struct('navn',navn,'T',T(:),'P',P(:),'U',U(:));
end

function x = hent(A,alternativer)
    navn = string(A.Properties.VariableNames);
    k = find(ismember(lower(navn),lower(string(alternativer))),1);
    if isempty(k)
        x = NaN(height(A),1);
    else
        x = tall(A.(char(navn(k))));
    end
end

function x = tall(v)
    % Fungerer ogsa hvis samme Excel-kolonne blander tall og tekst.
    if isnumeric(v)
        x = double(v(:));
    elseif iscell(v)
        x = NaN(numel(v),1);
        for k = 1:numel(v)
            if isnumeric(v{k}) && isscalar(v{k})
                x(k) = double(v{k});
            elseif ischar(v{k}) || isstring(v{k})
                x(k) = str2double(strrep(strtrim(string(v{k})),',','.'));
            end
        end
    else
        x = str2double(strrep(strtrim(string(v(:))),',','.'));
    end
    x = double(x(:));
end

function klokke = lesKlokke(v)
    % Leser bade '26 07:30:26' og '07:30:26'. Dag/dato brukes ikke.
    if isdatetime(v)
        klokke = hour(v(:))*3600 + minute(v(:))*60 + second(v(:));
        return;
    elseif isduration(v)
        klokke = seconds(v(:));
        return;
    end
    s = string(v(:));
    klokke = NaN(numel(s),1);
    for i = 1:numel(s)
        if ismissing(s(i)), continue; end
        deler = regexp(char(strtrim(s(i))), ...
            '(\d{1,2}):(\d{2}):(\d{2}(?:[.,]\d+)?)\s*$','tokens','once');
        if isempty(deler), continue; end
        a = str2double(strrep(string(deler),',','.'));
        if numel(a)==3 && all(isfinite(a))
            klokke(i) = 3600*a(1)+60*a(2)+a(3);
        end
    end
end

function idx = velgGrafIntervall(d,n,antall)
    x = (1:numel(d.forlopt))';
    f = figure('Name',sprintf('Velg intervall %d/%d – %s',n,antall,d.navn), ...
        'Color','w','Position',[100 100 1080 760]);
    felt = {'T','P','U'};
    overskrift = {'Temperatur (°C)','Trykk (hPa)','Luftfuktighet (%)'};
    far = lines(numel(d.sensorer));
    for k = 1:3
        subplot(3,1,k); hold on; grid on;
        for j = 1:numel(d.sensorer)
            s = d.sensorer(j);
            if any(isfinite(s.(felt{k})))
                plot(x,s.(felt{k}),'Color',far(j,:), ...
                    'DisplayName',s.navn,'LineWidth',1);
            end
        end
        ylabel(overskrift{k});
        if k == 1
            title(sprintf('%s – zoom gjerne inn, trykk deretter VELG INTERVALL',d.navn), ...
                'Interpreter','none');
        elseif k == 3
            xlabel('Radnummer i originalfilen (ikke sekunder)');
        end
        legend('Location','eastoutside','Interpreter','none');
        xlim([1 max(2,numel(x))]);
    end
    uicontrol('Parent',f,'Style','pushbutton','String','VELG INTERVALL', ...
        'Units','normalized','Position',[0.79 0.955 0.19 0.038], ...
        'FontWeight','bold','Callback',@(~,~)uiresume(f));

    fprintf('\n%s: Du kan zoome inn i figuren. Klikk VELG INTERVALL naar du er klar.\n',d.navn);
    uiwait(f);
    idx = [];
    if ~ishandle(f), return; end
    zoom(f,'off'); pan(f,'off');
    figure(f);
    subplot(3,1,1);
    title('Klikk START og SLUTT i temperaturgrafen (samme fysiske periode som MET)');
    fprintf('Klikk naa 2 ganger i temperaturgrafen: START, deretter SLUTT.\n');
    [klikk,~] = ginput(2);
    if numel(klikk) < 2 || ~ishandle(f)
        if ishandle(f), close(f); end
        return;
    end
    grenser = sort(max(1,min(numel(x),round(klikk(:)))));
    idx = (grenser(1):grenser(2))';
    if numel(idx) < 2
        close(f); error('Du valgte for kort intervall i %s.',d.navn);
    end
    fprintf('Valgt %s: rad %d til %d (%d rader).\n', ...
        d.navn,idx(1),idx(end),numel(idx));
    close(f);
end

function tegneSerie(t,y,navn,farge,bredde)
    t = t(:); y = y(:);
    % Bryt linjer ved store hopp/tilbakesprang i klokkeslett.
    brudd = find(diff(t) > 15 | diff(t) < -0.01);
    for i = numel(brudd):-1:1
        p = brudd(i);
        t = [t(1:p);NaN;t(p+1:end)]; %#ok<AGROW>
        y = [y(1:p);NaN;y(p+1:end)]; %#ok<AGROW>
    end
    plot(t,y,'-','Color',farge,'LineWidth',bredde,'DisplayName',navn);
end

function [avvik,tPar] = finnAvvik(tref,yref,ts,ys,vinduS)
    % Sammenlign ETT MET-punkt med gjennomsnittet av sensormålingene
    % i intervallet [MET-tid, MET-tid + vinduS). Ved 4 Hz blir dette
    % vanligvis 4 RUN-punkter, ved 1 Hz vanligvis 1 punkt.
    % Manglende intervaller utelates; ingen interpolering/ekstrapolering.
    tref = tref(:); yref = yref(:);
    ts = ts(:); ys = ys(:);
    gyldigSensor = isfinite(ts) & isfinite(ys);
    ts = ts(gyldigSensor);
    ys = ys(gyldigSensor);
    avvik = []; tPar = [];
    if isempty(ts), return; end

    gyldigRef = isfinite(tref) & isfinite(yref);
    tr = tref(gyldigRef);
    yr = yref(gyldigRef);
    for n = 1:numel(tr)
        iVindu = (ts >= tr(n)) & (ts < tr(n) + vinduS);
        if ~any(iVindu), continue; end
        sensorGjennomsnitt = mean(ys(iVindu));
        avvik(end+1,1) = sensorGjennomsnitt - yr(n); %#ok<AGROW>
        tPar(end+1,1) = tr(n); %#ok<AGROW>
    end
end
