%% SAMMENLIGN VALGTE FILER - INGEN FAST REFERANSE / INGEN HOYDEKOBLING
% Velg 2-10 CSV-filer fra SAMME test (f.eks. bare 6-meterstesten).
% Du velger START og SLUTT separat i HVER fil etter eventuell zoom.
% Filene identifiseres bare med eget FILNAVN og SENSORNAVN:
%    RUN000_drone_SHT35, RUN000_drone_BME280, RUN000_drone_BMP388,
%    6meter_drone_uhette_iMet, osv.
% Ingen fil er automatisk bakke-/drone-/MET-referanse.
%
% For hvert valgt intervall:
%   - 1-sekunds midler (lik tidsvekt ved ulik loggefrekvens)
%   - temperatur, RH, trykk, vanndamptrykk og refraktivitet N
%   - overlagrede grafer (relativ tid fra starten paa hvert valgt utsnitt)
%   - gjennomsnitt og standardavvik for hver sensor
%   - ALLE parvise forskjeller mellom middelverdiene
% Lagres i en ny mappe: sensoroversikt.csv, forskjeller_alle_par.csv,
%                        valgte_intervaller.csv og PDF-grafer.
%
% NB: iMet bruker COM Elapse. Interne iMet-klokker brukes IKKE.
% Siden start/slutt velges individuelt er ikke tidsseriene garantert
% synkroniserte paa sekundet. Derfor er parvise forskjeller mellom
% INTERVALLMIDLER; ikke sekundvis MAE/RMSE mot en oppdiktet referanse.
%
% Endre om oenskelig:
fjernIMetSpikes = false; % Standard: behold raadata; sett true for aa fjerne klare iMet-spikes
maksFiler = 10;

clearvars -except fjernIMetSpikes maksFiler; clc; close all;

%% 1) VELG FILER FRA DEN ENE TESTEN DU VIL ANALYSERE
[fn, mappe] = uigetfile({'*.csv;*.CSV','CSV-filer (*.csv, *.CSV)'}, ...
    'Velg filene du vil sammenligne fra SAMME test (Ctrl/Shift for flere)', ...
    'MultiSelect','on');
if isequal(fn,0), disp('Avbrutt.'); return; end
if ischar(fn), fn = {fn}; end
if numel(fn) < 2 || numel(fn) > maksFiler
    error('Velg mellom 2 og %d filer i samme kjoering. Du valgte %d.',maksFiler,numel(fn));
end

D = struct('fil',{},'t',{},'sensorer',{},'grenser',{});
for i = 1:numel(fn)
    fullfil = fullfile(mappe,fn{i});
    d = lesFil(fullfil,fjernIMetSpikes);
    fprintf('\n[%d/%d] %s: %d sensorer, %.1f sek registrert.\n', ...
        i,numel(fn),fn{i},numel(d.sensorer),max(d.t));
    for s = 1:numel(d.sensorer)
        fprintf('  %s\n',d.sensorer(s).navn);
    end
    d.grenser = velgIntervall(d,i,numel(fn));
    D(i) = orderfields(d,D);
end

%% 2) NY RESULTATMAPPE - BARE FOR VALGTE FILER
utmappe = fullfile(mappe,['Sammenligning_' datestr(now,'yyyymmdd_HHMMSS')]);
mkdir(utmappe);

% Registrer grensene i HVER fil sin egen tidsakse
Fil = strings(numel(D),1); Start_s = zeros(numel(D),1);
Slutt_s = zeros(numel(D),1); Varighet_s = zeros(numel(D),1);
for i=1:numel(D)
    Fil(i)=string(D(i).fil);
    Start_s(i)=D(i).grenser(1);
    Slutt_s(i)=D(i).grenser(2);
    Varighet_s(i)=diff(D(i).grenser);
end
intervaller = table(Fil,Start_s,Slutt_s,Varighet_s);
if max(Varighet_s)-min(Varighet_s)>max(5,0.25*min(Varighet_s))
    warning(['Valgte perioder har ulike varigheter. ' ...
        'Forskjeller mellom gjennomsnitt kan ogsaa skyldes tidsvariasjon.']);
end
writetable(intervaller,fullfile(utmappe,'valgte_intervaller.csv'));

%% 3) GJENNOMSNITT / STANDARDAVVIK AV 1-SEKUNDS MIDLER
parameter = {'T','RH','P','e','N'};
paramNavn = {'Temperatur','Relativ luftfuktighet','Lufttrykk', ...
             'Vanndamptrykk','Refraktivitet N'};
enheter = {'grader C','prosent','hPa','hPa','N-enheter'};

S = struct('navn',{},'fil',{},'t',{},'midler',{},'snitt',{},'sd',{},'antall',{});
for i=1:numel(D)
    g=D(i).grenser;
    for k=1:numel(D(i).sensorer)
        ss=D(i).sensorer(k);
        oo.navn=ss.navn;
        oo.fil=D(i).fil;
        oo.midler=struct();
        oo.snitt=NaN(1,5);oo.sd=NaN(1,5);oo.antall=zeros(1,5);
        oo.t=[];
        for p=1:5
            [tt,vv]=sekundmidler(D(i).t,ss.(parameter{p}),g);
            oo.midler.(parameter{p})=vv;
            if isempty(oo.t),oo.t=tt;end
            bruk=isfinite(vv);
            if any(bruk)
                oo.snitt(p)=mean(vv(bruk));
                oo.sd(p)=std(vv(bruk));
                oo.antall(p)=nnz(bruk);
            end
        end
        S(end+1)=orderfields(oo,S); %#ok<SAGROW>
    end
end

Sensor = string({S.navn})';
KildeFil = string({S.fil})';
Temp_C = arrayfun(@(x)x.snitt(1),S)';
RH_prosent = arrayfun(@(x)x.snitt(2),S)';
Trykk_hPa = arrayfun(@(x)x.snitt(3),S)';
Vanndamp_hPa = arrayfun(@(x)x.snitt(4),S)';
N_enheter = arrayfun(@(x)x.snitt(5),S)';
SD_T = arrayfun(@(x)x.sd(1),S)';
SD_RH = arrayfun(@(x)x.sd(2),S)';
SD_P = arrayfun(@(x)x.sd(3),S)';
SD_e = arrayfun(@(x)x.sd(4),S)';
SD_N = arrayfun(@(x)x.sd(5),S)';
AntallSek_T = arrayfun(@(x)x.antall(1),S)';
oversikt = table(Sensor,KildeFil,Temp_C,RH_prosent,Trykk_hPa, ...
    Vanndamp_hPa,N_enheter,SD_T,SD_RH,SD_P,SD_e,SD_N,AntallSek_T);
writetable(oversikt,fullfile(utmappe,'sensoroversikt.csv'));

fprintf('\n=== VALGTE SENSORER (MIDDELVERDIER) ===\n');
disp(oversikt(:,{'Sensor','Temp_C','RH_prosent','Trykk_hPa', ...
    'Vanndamp_hPa','N_enheter'}));

%% 4) ALLE PARVISE FORSKJELLER - INGEN AUTOMATISK REFERANSE
A = strings(0,1); B = strings(0,1); Parameter = strings(0,1);
Enhet = strings(0,1); Middel_A = []; Middel_B = []; A_minus_B = [];
for p=1:5
    for i=1:numel(S)-1
        for j=i+1:numel(S)
            if ~isfinite(S(i).snitt(p)) || ~isfinite(S(j).snitt(p))
                continue
            end
            A(end+1,1)=string(S(i).navn); %#ok<SAGROW>
            B(end+1,1)=string(S(j).navn); %#ok<SAGROW>
            Parameter(end+1,1)=string(paramNavn{p}); %#ok<SAGROW>
            Enhet(end+1,1)=string(enheter{p}); %#ok<SAGROW>
            Middel_A(end+1,1)=S(i).snitt(p); %#ok<SAGROW>
            Middel_B(end+1,1)=S(j).snitt(p); %#ok<SAGROW>
            A_minus_B(end+1,1)=S(i).snitt(p)-S(j).snitt(p); %#ok<SAGROW>
        end
    end
end
parvis=table(A,B,Parameter,Enhet,Middel_A,Middel_B,A_minus_B);
writetable(parvis,fullfile(utmappe,'forskjeller_alle_par.csv'));

%% 5) OVERLAGREDE TIDSSERIER (TID SIDEN VALGT INTERVALLSTART)
f=figure('Color','w','Name','Valgte maaleserier', ...
    'Position',[50 50 1350 960]);
farger=lines(numel(S));
for p=1:5
    ax=subplot(3,2,p);hold(ax,'on');grid(ax,'on');
    for k=1:numel(S)
        v=S(k).midler.(parameter{p});
        if ~any(isfinite(v)),continue;end
        t=(0:numel(v)-1)';
        plot(ax,t,v,'-','Color',farger(k,:), ...
            'LineWidth',1.1,'DisplayName',S(k).navn);
    end
    title(ax,paramNavn{p});xlabel(ax,'Sekunder fra valgt start');
    ylabel(ax,enheter{p});
    if p==1
        legend(ax,'Location','eastoutside','Interpreter','none', ...
            'FontSize',8);
    end
end
sgtitle(f,'Valgte stabile maaleperioder - filenes klokker er IKKE synkronisert');
lagreFigur(f,fullfile(utmappe,'tidsserier.pdf'));

%% 6) SAMMENLIGN MIDDELVERDIER MED GRAFER
f2=figure('Color','w','Name','Sammenligning av middelverdier', ...
    'Position',[80 60 1250 990]);
for p=1:5
    ax=subplot(3,2,p);hold(ax,'on');grid(ax,'on');
    mu=arrayfun(@(x)x.snitt(p),S)';
    sd=arrayfun(@(x)x.sd(p),S)';
    b=barh(ax,1:numel(S),mu,0.65,'FaceColor','flat');
    b.CData=farger;
    for j=1:numel(S)
        if isfinite(mu(j)) && isfinite(sd(j))
            plot(ax,[mu(j)-sd(j),mu(j)+sd(j)],[j j],'k-', ...
                'LineWidth',1.3,'HandleVisibility','off');
        end
    end
    set(ax,'YTick',1:numel(S),'YTickLabel',{S.navn}, ...
        'TickLabelInterpreter','none','FontSize',8,'YDir','reverse');
    xlabel(ax,enheter{p});title(ax,[paramNavn{p} ' (middel +/- SD)']);
end
sgtitle(f2,'Middelverdier i de manuelt valgte maaleintervallene');
lagreFigur(f2,fullfile(utmappe,'middelverdier.pdf'));

fprintf('\nFerdig. Resultatene ligger her:\n  %s\n',utmappe);
fprintf('  sensoroversikt.csv\n  forskjeller_alle_par.csv\n');
fprintf('  valgte_intervaller.csv\n  tidsserier.pdf\n  middelverdier.pdf\n');
fprintf(['\nNB: Forskjeller i CSV-tabellen er A minus B mellom MIDDELVERDIER.\n', ...
    'Det er ikke automatisk synkronisering eller en antatt fasit.\n']);

%% ======================= HJELPEFUNKSJONER ===========================
function d=lesFil(fullfil,fjernSpikes)
    [~,stamme,~]=fileparts(fullfil);
    fid=fopen(fullfil,'r');
    if fid<0,error('Kunne ikke lese %s.',fullfil);end
    h=fgetl(fid); fclose(fid);
    if sum(h==';')>sum(h==','),skille=';';else,skille=',';end
    A=readtable(fullfil,'Delimiter',skille,'VariableNamingRule','preserve');
    vn=A.Properties.VariableNames;
    d.fil=string(stamme);
    d.sensorer=struct('navn',{},'T',{},'RH',{},'P',{},'e',{},'N',{});
    if ismember('elapsed_ms',vn) && ismember('sht35_temperature_c',vn)
        d.t=kol(A,'elapsed_ms')/1000;
        pB=kol(A,'bme280_pressure_pa')/100;
        pZ=kol(A,'bmp388_pressure_pa')/100;
        tS=kol(A,'sht35_temperature_c');rS=kol(A,'sht35_rh_percent');
        tB=kol(A,'bme280_temperature_c');rB=kol(A,'bme280_rh_percent');
        tZ=kol(A,'bmp388_temperature_c');
        if ismember('sht35_ok',vn)
            bad=kol(A,'sht35_ok')~=1; tS(bad)=NaN;rS(bad)=NaN;
        end
        if ismember('bme280_ok',vn)
            bad=kol(A,'bme280_ok')~=1;tB(bad)=NaN;rB(bad)=NaN;pB(bad)=NaN;
        end
        if ismember('bmp388_ok',vn)
            bad=kol(A,'bmp388_ok')~=1;tZ(bad)=NaN;pZ(bad)=NaN;
        end
        % SHT35 maaler ikke trykk. BME280-trykk benyttes KUN i N-beregning.
        d.sensorer(1)=lagSensor([stamme '_SHT35'],tS,rS,NaN(size(tS)),pB);
        d.sensorer(2)=lagSensor([stamme '_BME280'],tB,rB,pB,pB);
        d.sensorer(3)=lagSensor([stamme '_BMP388'],tZ,NaN(size(tZ)),pZ,pZ);
    elseif ismember('COM Elapse',vn) && ...
            ismember('XQ-iMet-XQ Air Temperature',vn)
        d.t=(0:height(A)-1)';
        T=kol(A,'XQ-iMet-XQ Air Temperature');
        RH=kol(A,'XQ-iMet-XQ Humidity');
        P=kol(A,'XQ-iMet-XQ Pressure');
        if fjernSpikes
            % Testopptakene inneholder noen enkeltpakker med 22 C, 40 % RH
            % og ca. 1006 hPa midt i stabile serier rundt 12 C, 80 % og
            % 1020 hPa. Fjern KUN store samtidige avvik fra serie-median.
            gyldig=isfinite(T)&isfinite(RH)&isfinite(P);
            if nnz(gyldig)>10
                mT=median(T(gyldig));mRH=median(RH(gyldig));mP=median(P(gyldig));
                bad=abs(T-mT)>5 | abs(RH-mRH)>25 | abs(P-mP)>10;
                bad=bad & gyldig;
                if any(bad)
                    fprintf('  %s: utelater %d tydelige iMet-spikes (kan slas av i toppen).\n', ...
                        stamme,nnz(bad));
                    T(bad)=NaN;RH(bad)=NaN;P(bad)=NaN;
                end
            end
        end
        d.sensorer(1)=lagSensor([stamme '_iMet'],T,RH,P,P);
    else
        error(['Ukjent CSV-format i %s. Scriptet stoetter Arduino RUN-', ...
            'filer og iMet XQ2-loggene.'],fullfil);
    end
    d.t=double(d.t(:));
    if isempty(d.t) || ~any(isfinite(d.t)),error('Ingen gyldig tid i %s.',fullfil);end
    d.t=d.t-d.t(find(isfinite(d.t),1));
    if any(diff(d.t(isfinite(d.t))) < -0.01)
        warning('Tidsaksen i %s gaar bakover. Kontroller opptaket.',stamme);
    end
end

function v=kol(A,n)
    if ~ismember(n,A.Properties.VariableNames)
        error('CSV mangler kolonnen: %s',n);
    end
    v=A.(n);
    if isnumeric(v)
        v=double(v(:));
    else
        v=str2double(strrep(string(v(:)),',','.'));
    end
end

function s=lagSensor(navn,T,RH,Pvist,PforN)
    T=double(T(:));RH=double(RH(:));
    Pvist=double(Pvist(:));PforN=double(PforN(:));
    T(T < -45 | T > 55)=NaN;
    RH(RH < 0 | RH > 100)=NaN;
    Pvist(Pvist < 850 | Pvist > 1100)=NaN;
    PforN(PforN < 850 | PforN > 1100)=NaN;
    % Buck-tilnaerming til metningstrykket, med trykk-korreksjon
    es=6.1121.*exp((18.678-T./234.5).*T./(257.14+T));
    es=es.*(1.0007+3.46e-6.*PforN);
    e=RH./100.*es;
    TK=T+273.15;
    N=77.6.*PforN./TK - 5.6.*e./TK + 3.75e5.*e./(TK.^2);
    s=struct('navn',navn,'T',T,'RH',RH,'P',Pvist,'e',e,'N',N);
end

function g=velgIntervall(d,n,tot)
    f=figure('Color','w','Name',sprintf('Velg intervall: %s',d.fil), ...
        'Position',[100 90 1120 770]);
    ax=gobjects(3,1);
    felt={'T','RH','P'};
    ylab={'Temperatur (grader C)','Relativ luftfuktighet (%)','Lufttrykk (hPa)'};
    for p=1:3
        ax(p)=subplot(3,1,p);hold(ax(p),'on');grid(ax(p),'on');
        for k=1:numel(d.sensorer)
            s=d.sensorer(k);
            if any(isfinite(s.(felt{p})))
                plot(ax(p),d.t,s.(felt{p}),'-', ...
                    'LineWidth',0.9,'DisplayName',s.navn);
            end
        end
        ylabel(ax(p),ylab{p});
        if p==1,legend(ax(p),'Location','best','Interpreter','none');end
    end
    xlabel(ax(3),'Sekunder siden starten i DENNE filen');
    sgtitle(sprintf('Fil %d av %d: %s - zoom og velg stabil periode', ...
        n,tot,d.fil),'Interpreter','none');
    fprintf('\n%s: Zoom ved behov. Trykk knappen og klikk START og SLUTT i oeverste graf.\n',d.fil);
    b=uicontrol('Parent',f,'Style','pushbutton', ...
        'String','FERDIG MED ZOOM - VELG START/SLUTT', ...
        'Units','normalized','Position',[0.62 0.95 0.35 0.045], ...
        'FontWeight','bold','Callback',@(~,~)uiresume(f));
    uiwait(f);
    if ~ishandle(f),error('Intervallvalg avbrutt for %s.',d.fil);end
    zoom(f,'off');pan(f,'off');
    if ishandle(b),delete(b);end
    axes(ax(1)); %#ok<LAXES>
    [x,~]=ginput(2);
    if numel(x)<2,error('Du maa klikke baade start og slutt for %s.',d.fil);end
    g=sort(x(:))';
    g(1)=max(min(d.t),g(1));g(2)=min(max(d.t),g(2));
    if diff(g)<=0.5,error('Valgt intervall er for kort i %s.',d.fil);end
    fprintf('  Valgt %.2f - %.2f s (%.1f sekunder).\n',g(1),g(2),diff(g));
    close(f);
end

function [tt,out]=sekundmidler(t,v,g)
    ant=max(1,ceil(diff(g)));
    tt=(0:ant-1)';out=NaN(ant,1);
    m=isfinite(t)&isfinite(v)&t>=g(1)&t<g(2);
    if ~any(m),return;end
    sek=floor(t(m)-g(1));
    inRange=sek>=0&sek<ant;
    if any(inRange)
        val=v(m);
        out=accumarray(sek(inRange)+1,val(inRange),[ant,1],@mean,NaN);
    end
end


function lagreFigur(f,fil)
    try
        exportgraphics(f,fil,'ContentType','vector');
    catch ME
        warning('PDF-eksport feilet: %s',ME.message);
        [mappe,navn]=fileparts(fil);
        saveas(f,fullfile(mappe,[navn '.png']));
    end
end
