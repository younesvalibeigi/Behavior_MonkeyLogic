%% make_cirRad_stimuli.m
% One script for all cir/rad noise-level stimulus sets. Two choices:
%   noiseMethod : HOW the noise is made and what is kept equal across levels
%   levelMode   : HOW the numbers in `levels` are read (how much noise per level)
% Files are saved as
%   cir_0, cir_1, ..., cir_mid, rad_mid, ..., rad_1, rad_0
% cir_0 = clean circular grating, rad_0 = clean radial grating,
% cir_mid = rad_mid = the same full-noise image (cir_4 = rad_4 when 9 levels).
%
% =====================================================================
% noiseMethod
% =====================================================================
% 'walk'  -- THE PREVIOUS MONKEY'S ALGORITHM ("code you have to run" section,
%            stim_gen.perturb_1_step). Every step adds the same random matrix
%            of -1/0/+1 to cir and rad and holds pixel values in 0-255. Steps
%            accumulate, so each level continues from the one before.
%            Kept equal across levels: MEAN LUMINANCE only (pixel mean stays
%            ~127 because the steps and the 0/255 limits are symmetric).
%            Not controlled: contrast. Pixel contrast RISES with noise
%            (about 0.13 -> 0.29 RMS); contrast left after blurring FALLS
%            (about 0.11 -> 0.03). Fine, sharp 1-px noise.
%
% 'white' -- make_cirRad_noise_levels.m (the first new code). Image =
%            (1-p)*stimulus + p*white noise, then scaled.
%            Kept equal across levels: MEAN LUMINANCE and PIXEL RMS CONTRAST
%            (= targetRMS, also after clipping).
%            Not controlled: contrast after blurring (what coarse-scale
%            vision sees) falls as noise rises (about 0.11 -> 0.01), because
%            white noise puts its contrast at the finest scale. Sharp noise.
%
% 'spectral' -- the "blurry-looking" version. Image = (1-p)*stimulus +
%            p*noise, where the noise has the stimuli's own spatial-frequency
%            content (random phases) and, if matchEnvelope, their
%            strong-centre / weak-edge contrast profile.
%            Kept equal across levels: MEAN LUMINANCE, PIXEL RMS CONTRAST,
%            CONTRAST AFTER BLURRING (all spatial scales), and CENTRE / EDGE
%            CONTRAST. Only the shape information changes. The noise is
%            blob-like (same grain as the gratings), so it masks the shape
%            more strongly at the same p.
%
% Mean luminance is matched in PIXEL values in all three. It is matched in
% real luminance (cd/m^2) only on a gamma-corrected (linearised) screen.
%
% =====================================================================
% levelMode  (applies to `levels`, which run cir end -1 ... 0 ... +1 rad end)
% =====================================================================
% 'correlation' -- |level| = CORRELATION r of the noisy image with its clean
%            image, inside the circle. 1 = clean, 0.70 = r 0.70, 0 = no shape.
%            Levels are evenly spaced in "how much shape is left".
%
% 'snr'    -- |level| is read as in make_cirRad_noise_levels.m: noise fraction
%            p = 1 - |level| and SNR = (1-p)^2 / p^2 (signal power / noise
%            power). Converted to the matching correlation
%            r = sqrt(SNR / (1 + SNR)). Easier levels than 'correlation':
%            |level| 0.92 -> r 0.996, 0.70 -> r 0.919, 0.40 -> r 0.555.
%
% 'old_level' -- ONLY with noiseMethod = 'walk'. Reproduces the PREVIOUS
%            MONKEY'S LEVEL SCHEDULE: `oldLevels` are the old level numbers
%            (0-120, the files cir0 ... cir120). Old level i = the walk after
%            5*i*(i+1) steps (perturb_1_step was called with 10*i steps at
%            each level i). `levels` is ignored except for its length.
%
% WHICH ONE IS THE PREVIOUS MONKEY?  noiseMethod = 'walk' + levelMode =
% 'old_level'. The previous monkey used NEITHER 'correlation' NOR 'snr':
% its levels were walk step counts, and its SNR.mat holds a rescaled PSNR
% (pixel distance from the clean image), which is neither r nor SNR here.
% To compare monkeys, use the MEASURED r (r_with_own_clean in the CSV here;
% r_with_0 from analyze_stim_stats.m for the old images), which means the
% same thing for every method and mode.
%
% For 'correlation' and 'snr' with 'walk', the walk stops at the step whose
% correlation is closest to the target. With 'white' / 'spectral' the noise
% fraction p is set to give the target r; the achieved r is measured.
%
% =====================================================================
% Saved in the output folder
% =====================================================================
%   yymmdd_<label>_HHMM_<noiseMethod>_<levelMode>_cirRad_n<n>   (current folder)
%   cir_*.png, rad_*.png       the stimuli
%   stim_levels.csv / .mat     per image: target r and SNR, ACHIEVED r and SNR
%                              (both always saved, whichever mode you choose),
%                              noise fraction p (white/spectral), walk steps
%                              and old level (walk), mean luminance, pixel RMS
%                              contrast, contrast after blur, centre/edge
%                              contrast, % pixels at 0 or 255; the .mat also
%                              holds every setting
%   preview_levels.png         all levels in one row
clear; clc;

%% ======================= Settings =======================
noiseMethod = 'walk';          % 'walk' | 'white' | 'spectral'   (see header)
levelMode   = 'correlation';   % 'correlation' | 'snr' | 'old_level'   (see header)

levels    = [-1, -0.92, -0.70, -0.40, 0, 0.40, 0.70, 0.92, 1];  % cir end ... rad end
oldLevels = [0, 10, 36, 72, 120];   % 'old_level' only: old level numbers, clean -> full noise
                                    % (one per cir level: numel = (numel(levels)+1)/2)

% ---- Clean stimuli ----
stimSource      = 'generate';  % 'generate' = same formulas as cir_grating, rad_grating, ablend
                               % 'file'     = load cirFile / radFile from srcFolder
srcFolder       = 'C:\Users\yvalib\AppData\Roaming\MathWorks\MATLAB Add-Ons\NIMHMonkeyLogic20x2E4@2.4.2\task\Behavior_MonkeyLogic\15_RFmap_stimShow_DMS_DiffLatency\stimulus';
cirFile         = 'cir0.png';
radFile         = 'rad0.png';
imagesize       = 500;         % 'generate': px
cyclesPerRadius = 7.5;         % 'generate': circular grating
numberOfCycles  = 11;          % 'generate': radial grating
alpha           = 2.7;         % 'generate': ablend Gaussian (as before)
bgValue         = 127;         % grey background, 0-255 (as before)

% ---- 'walk' ----
fullNoiseR = 0.01;    % middle level: walk until correlation <= this ('correlation'/'snr')
maxSteps   = 300000;  % safety limit
useGPU     = false;   % true = walk on the GPU (Parallel Computing Toolbox)

% ---- 'white' ----
noiseType    = 'gaussian';  % 'gaussian' or 'uniform'
noiseGrainPx = 1;           % noise pixel size (1 = finest)

% ---- 'white' and 'spectral' ----
targetRMS = [];   % pixel RMS contrast inside the circle (0-1); [] = lower of the two clean images
nIterClip = 25;   % iterations that restore mean and RMS after clipping

% ---- 'spectral' ----
matchEnvelope = true;   % also match the strong-centre / weak-edge contrast profile
envSmoothPx   = 5;

% ---- All ----
visibleBlurPx = 3;      % blur (px) for the "contrast after blurring" measure
saveRGB       = true;   % 3-channel PNGs like the old stimuli
seed          = 1;

%% ======================= Checks and level targets =======================
noiseMethod = lower(noiseMethod);
levelMode   = lower(levelMode);
if ~ismember(noiseMethod, {'walk', 'white', 'spectral'})
    error('noiseMethod must be ''walk'', ''white'' or ''spectral''.');
end
if ~ismember(levelMode, {'correlation', 'snr', 'old_level'})
    error('levelMode must be ''correlation'', ''snr'' or ''old_level''.');
end
if strcmp(levelMode, 'old_level') && ~strcmp(noiseMethod, 'walk')
    error('levelMode ''old_level'' only exists for noiseMethod ''walk''.');
end
n_levels = numel(levels);
nPer     = ceil(n_levels / 2);
if mod(n_levels, 2) == 0 || levels(nPer) ~= 0
    error('levels must have an odd number of entries with 0 in the middle.');
end
absLev = abs(levels(1:nPer));
if any(diff(absLev) >= 0)
    error('|levels| must decrease from the ends to the middle.');
end

oldSteps = nan(1, nPer);
switch levelMode
    case 'correlation'
        targetR = absLev;
    case 'snr'
        pS      = 1 - absLev;
        targetR = (1 - pS) ./ sqrt((1 - pS).^2 + pS.^2);
    case 'old_level'
        if numel(oldLevels) ~= nPer || oldLevels(1) ~= 0 || any(diff(oldLevels) <= 0)
            error('oldLevels needs %d increasing values starting at 0.', nPer);
        end
        oldSteps = 5 * oldLevels .* (oldLevels + 1);
        targetR  = nan(1, nPer);
end
if ~strcmp(levelMode, 'old_level')
    targetR(1) = 1;
    if strcmp(noiseMethod, 'walk'), targetR(end) = fullNoiseR; else, targetR(end) = 0; end
end
targetSNR = targetR.^2 ./ (1 - targetR.^2);
pMix      = sqrt(1 - targetR.^2) ./ (sqrt(1 - targetR.^2) + targetR);  % white/spectral noise fraction

fprintf('noiseMethod = %s, levelMode = %s\n', noiseMethod, levelMode);
for k = 1:nPer
    if strcmp(levelMode, 'old_level')
        fprintf('  level %d: old level %d = %d walk steps\n', k - 1, oldLevels(k), oldSteps(k));
    else
        fprintf('  level %d: |level| %.2f -> target r = %.4f, SNR = %.4g (%.2f dB)\n', ...
            k - 1, absLev(k), targetR(k), targetSNR(k), 10*log10(targetSNR(k)));
    end
end

%% ======================= Output folder =======================
nowDT    = datetime('now');
dateStr  = char(nowDT, 'yyMMdd');
timeStr  = char(nowDT, 'HHmm');
baseName = sprintf('%s_%s_cirRad_n%d', noiseMethod, levelMode, n_levels);
existing = dir(fullfile(pwd, [dateStr '_*']));
used = '';
for i = 1:numel(existing)
    tok = regexp(existing(i).name, ['^' dateStr '_([a-z])_'], 'tokens', 'once');
    if ~isempty(tok), used(end+1) = tok{1}; end %#ok<AGROW>
end
if isempty(used), label = 'a'; else, label = char(max(used) + 1); end
if label > 'z', error('All labels a-z are already used for %s.', dateStr); end
outFolder = fullfile(pwd, sprintf('%s_%s_%s_%s', dateStr, label, timeStr, baseName));
mkdir(outFolder);
fprintf('Output folder: %s\n', outFolder);

%% ======================= Clean stimuli (uint8, 0-255) =======================
clean8 = cell(1, 2);
switch lower(stimSource)
    case 'generate'
        N = imagesize;  H = N;  W = N;
        [X, Y] = meshgrid(1:N, 1:N);
        xc  = (N + 1) / 2;
        rr  = hypot(X - xc, Y - xc);
        th  = atan2(Y - xc, X - xc);
        ppc = (N / 2) / cyclesPerRadius;
        cirG = uint8((sin(2*pi*rr/ppc + pi/2) + 1) * 128);        % cir_grating
        radG = uint8((sin(th * numberOfCycles) + 1) * 127.5);     % rad_grating
        n1 = (0:N-1)' - (N-1)/2;                                   % gausswin(N, alpha)
        g1 = exp(-0.5 * (alpha * n1 / ((N-1)/2)).^2);
        G  = g1 * g1';
        clean8{1} = uint8(G .* double(cirG) + (1 - G) * bgValue); % ablend
        clean8{2} = uint8(G .* double(radG) + (1 - G) * bgValue);
    case 'file'
        c1 = load_gray(fullfile(srcFolder, cirFile));
        c2 = load_gray(fullfile(srcFolder, radFile));
        if ~isequal(size(c1), size(c2)), error('%s and %s differ in size.', cirFile, radFile); end
        clean8 = {im2uint8(c1), im2uint8(c2)};
        [H, W] = size(clean8{1});
        [X, Y] = meshgrid(1:W, 1:H);
    otherwise
        error('stimSource must be ''generate'' or ''file''.');
end
rc   = hypot(X - W/2, Y - H/2);              % as circular_mask
R    = min(H, W) / 2;
mask = rc <= R;
win  = double(mask);
for s = 1:2
    c = clean8{s};  c(~mask) = bgValue;  clean8{s} = c;
end
stimName = {'cir', 'rad'};

%% ======================= Make the levels =======================
imgs8     = cell(2, nPer);               % uint8 images, as saved
walkSteps = nan(1, nPer);
tic;
switch noiseMethod
    case 'walk'
        refc = cell(1, 2);
        for s = 1:2
            v = double(clean8{s}(mask));  refc{s} = v - mean(v);
        end
        rng(seed);
        C  = int16(clean8{1}(mask));
        Rv = int16(clean8{2}(mask));
        nPix = numel(C);
        if useGPU
            C = gpuArray(C);  Rv = gpuArray(Rv);
            rnd = @() randi([-1 1], nPix, 1, 'int16', 'gpuArray');
        else
            rnd = @() randi([-1 1], nPix, 1, 'int16');
        end
        meanR = @(C, Rv) (corr_centered(double(gather(C)), refc{1}) + ...
                          corr_centered(double(gather(Rv)), refc{2})) / 2;

        states = cell(nPer, 2);
        states{1,1} = gather(C);  states{1,2} = gather(Rv);
        walkSteps(1) = 0;
        total = 0;
        for k = 2:nPer
            if strcmp(levelMode, 'old_level')
                % Exact old schedule: walk to 5*i*(i+1) steps
                for s1 = 1:(oldSteps(k) - total)
                    m  = rnd();
                    C  = min(max(C + m, 0), 255);
                    Rv = min(max(Rv + m, 0), 255);
                end
                total = oldSteps(k);
            else
                tgt = targetR(k);
                % coarse: chunks of 2% of the steps so far (at least 10)
                while true
                    Cp = C;  Rp = Rv;  totalP = total;
                    nS = max(10, round(0.02 * total));
                    for s1 = 1:nS
                        m  = rnd();
                        C  = min(max(C + m, 0), 255);
                        Rv = min(max(Rv + m, 0), 255);
                    end
                    total = total + nS;
                    if meanR(C, Rv) <= tgt, break; end
                    if total > maxSteps
                        warning('maxSteps reached before r = %.3f (now %.3f).', tgt, meanR(C, Rv));
                        break;
                    end
                end
                % fine: redo the last chunk one step at a time, keep the step
                % closest to the target (not needed for the full-noise level)
                if k < nPer
                    C = Cp;  Rv = Rp;  total = totalP;
                    rPrev = meanR(C, Rv);
                    while true
                        Cp = C;  Rp = Rv;
                        m  = rnd();
                        C  = min(max(C + m, 0), 255);
                        Rv = min(max(Rv + m, 0), 255);
                        total = total + 1;
                        rNow = meanR(C, Rv);
                        if rNow <= tgt
                            if abs(rPrev - tgt) < abs(rNow - tgt)
                                C = Cp;  Rv = Rp;  total = total - 1;
                            end
                            break;
                        end
                        rPrev = rNow;
                    end
                end
            end
            states{k,1} = gather(C);  states{k,2} = gather(Rv);
            walkSteps(k) = total;
            fprintf('  level %d: %d walk steps, mean r = %.3f (%.1f s)\n', ...
                k - 1, total, meanR(states{k,1}, states{k,2}), toc);
        end
        for s = 1:2
            for k = 1:nPer
                if k == nPer, v = states{k, 1}; else, v = states{k, s}; end  % shared full noise
                im = clean8{s};  im(:) = bgValue;  im(mask) = uint8(v);
                imgs8{s, k} = im;
            end
        end

    case {'white', 'spectral'}
        bg  = bgValue / 255;
        cl  = {im2double(clean8{1}), im2double(clean8{2})};
        rms0 = [std(cl{1}(mask), 1), std(cl{2}(mask), 1)];
        if isempty(targetRMS), targetRMS = min(rms0); end
        fprintf('Clean RMS contrast: cir = %.4f, rad = %.4f -> target = %.4f\n', rms0, targetRMS);
        stims = {unit_rms(cl{1}, mask) .* win, unit_rms(cl{2}, mask) .* win};

        if strcmp(noiseMethod, 'spectral')
            % Radially averaged amplitude spectrum of the two stimuli
            fx  = [0:ceil(W/2)-1, -floor(W/2):-1] / W;
            fy  = [0:ceil(H/2)-1, -floor(H/2):-1]' / H;
            [FX, FY] = meshgrid(fx, fy);
            fr  = hypot(FX, FY);
            nb  = 200;
            bin = min(floor(fr / max(fr(:)) * nb) + 1, nb);
            cnt = max(accumarray(bin(:), 1, [nb 1]), 1);
            P   = zeros(nb, 1);
            for s = 1:2
                Ps = abs(fft2(stims{s})) .^ 2;
                P  = P + accumarray(bin(:), Ps(:), [nb 1]) ./ cnt;
            end
            Aiso = sqrt(P / 2);
            Aiso = Aiso(bin);
            % Contrast-vs-radius profile of the two stimuli, smoothed
            rb   = round(rc) + 1;
            nR   = max(rb(:));
            cntR = max(accumarray(rb(:), 1, [nR 1]), 1);
            env  = zeros(nR, 1);
            for s = 1:2
                env = env + accumarray(rb(:), stims{s}(:) .^ 2, [nR 1]) ./ cntR;
            end
            env = sqrt(env / 2);
            hw  = ceil(3 * envSmoothPx);
            kk  = exp(-(-hw:hw)' .^ 2 / (2 * envSmoothPx ^ 2));  kk = kk / sum(kk);
            env = conv([repmat(env(1), hw, 1); env; repmat(env(end), hw, 1)], kk, 'valid');
            E   = env(rb) .* win;
        end

        rng(seed);
        noises = cell(nPer, 1);
        for k = 1:nPer
            if strcmp(noiseMethod, 'white')
                hS = ceil(H / noiseGrainPx);  wS = ceil(W / noiseGrainPx);
                switch lower(noiseType)
                    case 'gaussian', nz = randn(hS, wS);
                    case 'uniform',  nz = rand(hS, wS) - 0.5;
                    otherwise, error('noiseType must be ''gaussian'' or ''uniform''.');
                end
                nz = kron(nz, ones(noiseGrainPx));
                nz = nz(1:H, 1:W);
            else
                ph = angle(fft2(randn(H, W)));
                nz = real(ifft2(Aiso .* exp(1i * ph)));
                if matchEnvelope, nz = nz .* E; end
            end
            noises{k} = unit_rms(nz, mask) .* win;
        end

        for s = 1:2
            for k = 1:nPer
                mix = (1 - pMix(k)) * stims{s} + pMix(k) * noises{k};
                img = render(mix, win, mask, bg, targetRMS, nIterClip);
                imgs8{s, k} = im2uint8(img);
            end
        end
end
fprintf('Images made in %.1f s\n', toc);

%% ======================= Save images and per-image stats =======================
refOut = cell(1, 2);                          % clean reference = level 0 of each stimulus
for s = 1:2
    v = double(imgs8{s, 1}(mask));  refOut{s} = v - mean(v);
end
centre = rc < R/3;
outer  = rc > 2*R/3 & mask;
rows   = {};
for s = 1:2
    for k = 1:nPer
        im   = imgs8{s, k};
        name = sprintf('%s_%d', stimName{s}, k - 1);
        if saveRGB, imwrite(repmat(im, [1 1 3]), fullfile(outFolder, [name '.png']));
        else,       imwrite(im, fullfile(outFolder, [name '.png'])); end

        f    = double(im) / 255;
        fb   = imgaussfilt(f, visibleBlurPx);
        vd   = double(im(mask));
        rOwn = corr_centered(vd, refOut{s});
        rOth = corr_centered(vd, refOut{3 - s});
        snr  = rOwn^2 / (1 - rOwn^2);
        if s == 1, signedLev = levels(k); else, signedLev = levels(n_levels - k + 1); end
        if strcmp(levelMode, 'old_level'), oldL = oldLevels(k); else, oldL = NaN; end
        if strcmp(noiseMethod, 'walk'), pCol = NaN; else, pCol = pMix(k); end

        rows(end+1, :) = {string(noiseMethod), string(levelMode), string(stimName{s}), k - 1, ...
            signedLev, oldL, targetR(k), targetSNR(k), pCol, walkSteps(k), ...
            rOwn, snr, 10*log10(snr), rOth, ...
            mean(f(mask)), std(f(mask), 1), std(fb(mask), 1), std(f(centre), 1), std(f(outer), 1), ...
            100 * mean(im(mask) == 0 | im(mask) == 255), string(name)}; %#ok<SAGROW>
    end
end
T = cell2table(rows, 'VariableNames', {'noise_method', 'level_mode', 'stim', 'level', ...
    'signed_level', 'old_level', 'target_r', 'target_SNR', 'noise_frac_p', 'walk_steps', ...
    'r_with_own_clean', 'SNR', 'SNR_dB', 'r_with_other_clean', ...
    'mean_lum', 'rms_contrast', 'rms_after_blur', 'rms_centre', 'rms_edge', ...
    'pct_at_0_or_255', 'file'});
writetable(T, fullfile(outFolder, 'stim_levels.csv'));
disp(T(:, {'file', 'target_r', 'r_with_own_clean', 'SNR_dB', 'mean_lum', 'rms_contrast', 'rms_after_blur'}));
save(fullfile(outFolder, 'stim_levels.mat'), 'T', 'noiseMethod', 'levelMode', 'levels', 'oldLevels', ...
    'oldSteps', 'targetR', 'targetSNR', 'pMix', 'walkSteps', 'stimSource', 'srcFolder', 'cirFile', ...
    'radFile', 'imagesize', 'cyclesPerRadius', 'numberOfCycles', 'alpha', 'bgValue', 'fullNoiseR', ...
    'noiseType', 'noiseGrainPx', 'targetRMS', 'nIterClip', 'matchEnvelope', 'envSmoothPx', ...
    'visibleBlurPx', 'seed', 'mask');

%% ======================= Look at the levels =======================
order = [ones(nPer, 1), (1:nPer)'; 2 * ones(nPer - 1, 1), (nPer-1:-1:1)'];
f1 = figure('Name', sprintf('cir / rad levels: %s, %s', noiseMethod, levelMode), ...
    'Color', 'w', 'Position', [50 300 220*n_levels 320]);
tl = tiledlayout(f1, 1, n_levels, 'TileSpacing', 'compact', 'Padding', 'compact');
for i = 1:n_levels
    s = order(i, 1);  k = order(i, 2);
    sel = T.stim == stimName{s} & T.level == k - 1;
    nexttile(tl);
    imshow(imgs8{s, k});
    title(sprintf('%s_%d\nr = %.2f, SNR = %.1f dB', stimName{s}, k - 1, ...
        T.r_with_own_clean(sel), T.SNR_dB(sel)), 'Interpreter', 'none', 'FontSize', 9);
end
title(tl, sprintf('noiseMethod = %s, levelMode = %s', noiseMethod, levelMode), 'Interpreter', 'none');
exportgraphics(f1, fullfile(outFolder, 'preview_levels.png'), 'Resolution', 150);

f2 = figure('Name', 'What changes across levels', 'Color', 'w', 'Position', [50 50 1100 280]);
vars = {'mean_lum', 'rms_contrast', 'rms_after_blur', 'r_with_own_clean'};
for v = 1:numel(vars)
    subplot(1, numel(vars), v);  hold on;
    for s = 1:2
        sel = T.stim == stimName{s};
        plot(T.level(sel), T.(vars{v})(sel), '-o', 'DisplayName', stimName{s});
    end
    xlabel('level (0 = clean)');  title(vars{v}, 'Interpreter', 'none');
end
legend('Location', 'best');
fprintf('Done in %.1f s. Saved to:\n%s\n', toc, outFolder);

%% ======================= Helper functions =======================
function img = load_gray(f)
% Reads an image as grayscale double in [0, 1].
    img = im2double(imread(f));
    if size(img, 3) == 3
        img = rgb2gray(img);
    elseif size(img, 3) > 1
        img = img(:, :, 1);
    end
end

function z = unit_rms(img, mask)
% Zero mean and unit RMS inside the circle.
    z = img - mean(img(mask));
    z = z / std(z(mask), 1);
end

function img = render(mix, win, mask, bg, tgt, nIter)
% Scales mix to RMS tgt around mean bg inside the circle and clips to 0-1.
% Clipping lowers RMS and can shift the mean, so scale and offset are
% corrected until the CLIPPED image has mean bg and RMS tgt.
    sc  = tgt / std(mix(mask), 1);
    off = 0;
    for it = 1:nIter
        img = min(max(bg + win .* (off + sc * mix), 0), 1);
        c   = img(mask);
        sc  = sc * tgt / std(c, 1);
        off = off + (bg - mean(c));
    end
    img = min(max(bg + win .* (off + sc * mix), 0), 1);
end

function r = corr_centered(x, refc)
% Pearson correlation of x with a reference that is already mean-subtracted.
    x = x - mean(x);
    r = (x' * refc) / sqrt((x' * x) * (refc' * refc));
end