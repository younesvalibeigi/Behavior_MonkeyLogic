function [C, timingfile, userdefined_trialholder] = morph_show10img_userloop(MLConfig, TrialRecord) %#ok<INUSL>
% MORPH_SHOW10IMG_USERLOOP  Morph levels LEI_0 ... LEI_K (= MEI_K) ... MEI_0,
% 10 images per trial, every level shown `redundancy` times in random order.
%
% Timing file: stimulus_show10img.m (unchanged): fixation, then 10 images,
% each stim_time ON and `delay` OFF, reward after the 10th image. Its
% editable menu sets delay, stim_time, reward_duration, reward_interval and
% probabilities_drops.
%
% ---------------- HOW TO USE ----------------
% In MonkeyLogic, load THIS file as the conditions file. Edit the SETTINGS
% block below. morph_dir = '' opens a folder dialog when the task starts.
%
% ---------------- THE MORPH FOLDER ----------------
% Must contain the PNGs and, preferably, morph_levels.csv:
%       level,t,file
%       1,0,LEI_0
%       ...
%       5,0.5,LEI_4 / MEI_4      <- shared middle: shown once, as LEI_4
%       ...
%       9,1,MEI_0
% Any number of levels works (7, 9, ...). Without the csv, the levels are
% taken from the file names: LEI_0, LEI_1, ..., LEI_K, then MEI_(K-1), ..., MEI_0
% (MEI_K is the same image as LEI_K and is not shown twice).
%
% ---------------- THE ORDER ----------------
% One "pass" = every level once, in random order. `redundancy` passes are
% put one after another and cut into trials of 10 images, so levels are
% spread evenly over the session and mixed inside trials. With
% no_back_to_back = true, a level is never shown twice in a row.
% If levels x redundancy is not a multiple of 10, the last trial is filled
% with extra images from one more pass (printed at the start; their
% grat_pass value is > redundancy, so you can drop them in the analysis).
% A failed trial (any error) is repeated with the same 10 images, in the same
% order. The task stops by itself after the last trial is completed correctly.
%
% ---------------- SAVED IN EVERY TRIAL (beh(t).UserVars) ----------------
%   morph_level        1 x 10, level number of each image (1 = LEI_0 ... last = MEI_0)
%   morph_t            1 x 10, morph value t of each image (from the csv, else NaN)
%   morph_files        the 10 file names, separated by ';'
%   morph_level_files  all level file names in level order, separated by ';'
%   morph_dir          the folder used
%   grat_plan_trial    trial number in the plan, grat_attempt = attempt number
%   grat_pass          1 x 10, pass of each image (> redundancy = filler)
%   grat_redundancy, grat_plan_seed, grat_center, grat_img_size_deg, grat_pxperdeg
%   prob_stimulus      = 2..11 (images shown in the order of the TaskObjects)
% A copy of the whole plan is also saved as morph_plan_<date>.mat in the task folder.

C = [];
timingfile = 'stimulus_show10img.m';
userdefined_trialholder = '';

% MonkeyLogic calls the userloop once only to get the timing file name.
persistent timing_filename_returned
if isempty(timing_filename_returned)
    timing_filename_returned = true;
    return
end

%% ===================== SETTINGS (edit per session) =====================
morph_dir       = 'C:\Users\yvalib\AppData\Roaming\MathWorks\MATLAB Add-Ons\NIMHMonkeyLogic20x2E4@2.4.2\task\Behavior_MonkeyLogic\18_NED_MorphLevels\261203_a_1126_morphs_42_n9';            % folder with the morph PNGs (+ morph_levels.csv); '' = choose in a dialog
redundancy      = 10;            % presentations of every morph level
fix_xy          = [0 0];         % fixation point (deg)
img_center      = [-3.0 -0.5];   % image centre (deg), on the RF
img_size_deg    = 6;             % image width = height (deg)
pxperdeg        = 36.039;        % must match MonkeyLogic's screen setting
no_back_to_back = true;          % never show the same level twice in a row
IMGS_PER_TRIAL  = 10;            % fixed by stimulus_show10img.m

%% ===================== PERSISTENT STATE =====================
persistent init_done lev plan plan_pass nTrials trial_ptr attempt n_logged seed img_dir

%% ===================== ONE-TIME INIT =====================
if isempty(init_done)
    % ---- 1) folder ----
    img_dir = morph_dir;
    if isempty(img_dir)
        img_dir = uigetdir(pwd, 'Choose the folder with the morph images');
        if isequal(img_dir, 0)
            error('morph userloop: no folder chosen.');
        end
    end
    if ~isfolder(img_dir)
        error('morph userloop: folder not found: %s', img_dir);
    end
    if any(ismember(img_dir, ',()'))
        error(['morph userloop: the folder path contains a comma or a parenthesis, which ' ...
               'MonkeyLogic''s pic(...) cannot read. Rename or move the folder:\n  %s'], img_dir);
    end

    % ---- 2) morph levels ----
    lev  = readMorphLevels(img_dir);
    nLev = numel(lev.file);

    % ---- 3) random plan (new seed every session) ----
    rng('shuffle');
    s = rng;
    seed = s.Seed;
    [plan, plan_pass] = makePlan(nLev, redundancy, IMGS_PER_TRIAL, no_back_to_back);
    nTrials   = size(plan, 1);
    trial_ptr = 1;
    attempt   = 1;
    n_logged  = numel(TrialRecord.TrialErrors);

    % ---- 4) report and save the plan ----
    nExtra = nTrials*IMGS_PER_TRIAL - nLev*redundancy;
    fprintf('[morph] %d levels (from %s): %s\n', nLev, lev.source, strjoin(lev.file, ', '));
    fprintf('[morph] folder: %s\n', img_dir);
    fprintf('[morph] %d presentations per level -> %d trials of %d images', ...
        redundancy, nTrials, IMGS_PER_TRIAL);
    if nExtra > 0
        fprintf(' (%d filler images in the last trial)', nExtra);
    end
    fprintf('\n');
    try
        plan_file = fullfile(pwd, sprintf('morph_plan_%s.mat', datestr(now, 'yymmdd_HHMMSS')));
        save(plan_file, 'plan', 'plan_pass', 'lev', 'redundancy', 'seed', 'img_dir', ...
            'img_center', 'img_size_deg', 'pxperdeg', 'fix_xy');
    catch err
        warning('morph userloop: could not save the plan file (%s).', err.message);
    end

    init_done = true;
end

%% ===================== RESULT OF THE PREVIOUS TRIAL =====================
% Correct (error 0): go to the next planned trial. Any error: repeat the same 10 images.
ntr = numel(TrialRecord.TrialErrors);
if ntr > n_logged
    if TrialRecord.TrialErrors(end) == 0
        trial_ptr = trial_ptr + 1;
        attempt   = 1;
    else
        attempt = attempt + 1;
    end
    n_logged = ntr;
end
if trial_ptr > nTrials          % plan finished (the timing file has already stopped the task)
    trial_ptr = nTrials;
end

%% ===================== TaskObjects OF THIS TRIAL =====================
ids  = plan(trial_ptr, :);                      % level numbers, in display order
w_px = img_size_deg * pxperdeg;
C = {sprintf('fix(%f,%f)', fix_xy(1), fix_xy(2))};
for k = 1:IMGS_PER_TRIAL
    C{end+1} = sprintf('pic(%s,%f,%f,%f,%f)', lev.path{ids(k)}, ...
        img_center(1), img_center(2), w_px, w_px); %#ok<AGROW>
end

% Values the timing file saves with bhv_variable (and its userloop switches)
TrialRecord.User.grat_bhv_vars = { ...
    'morph_level',       ids, ...
    'morph_t',           lev.t(ids), ...
    'morph_files',       strjoin(lev.file(ids), ';'), ...
    'morph_level_files', strjoin(lev.file, ';'), ...
    'morph_dir',         img_dir, ...
    'grat_plan_trial',   trial_ptr, ...
    'grat_attempt',      attempt, ...
    'grat_pass',         plan_pass(trial_ptr, :), ...
    'grat_redundancy',   redundancy, ...
    'grat_plan_seed',    seed, ...
    'grat_center',       img_center, ...
    'grat_img_size_deg', img_size_deg, ...
    'grat_pxperdeg',     pxperdeg};
TrialRecord.User.grat_is_last_trial = (trial_ptr == nTrials);   % timing file stops after it
TrialRecord.User.grat_pxperdeg      = pxperdeg;                 % timing file checks the screen

TrialRecord.NextBlock     = 1;
TrialRecord.NextCondition = trial_ptr;                          % shown in MonkeyLogic's panel
end

% =====================================================================
function lev = readMorphLevels(d)
% Level list from morph_levels.csv, or from the LEI_*/MEI_* file names.
    csvf  = fullfile(d, 'morph_levels.csv');
    pairs = cell(0, 2);                           % shared middle: {name shown, same-image name}
    if isfile(csvf)
        T = readtable(csvf, 'TextType', 'char', 'Delimiter', ',');
        if ~all(ismember({'level', 'file'}, T.Properties.VariableNames))
            error('morph userloop: %s needs the columns level and file.', csvf);
        end
        T = sortrows(T, 'level');
        files = cell(height(T), 1);
        for i = 1:height(T)
            parts = strtrim(strsplit(T.file{i}, '/'));    % 'LEI_4 / MEI_4' -> 'LEI_4'
            files{i} = parts{1};
            if numel(parts) > 1, pairs(end+1, :) = parts(1:2); end %#ok<AGROW>
        end
        if ismember('t', T.Properties.VariableNames)
            t = double(T.t(:)).';
        else
            t = nan(1, numel(files));
        end
        lev.source = 'morph_levels.csv';
    else
        L = dir(fullfile(d, 'LEI_*.png'));
        M = dir(fullfile(d, 'MEI_*.png'));
        if isempty(L) || isempty(M)
            error('morph userloop: no morph_levels.csv and no LEI_*.png / MEI_*.png in %s', d);
        end
        ln = cellfun(@(s) sscanf(s, 'LEI_%d'), {L.name});
        mn = cellfun(@(s) sscanf(s, 'MEI_%d'), {M.name});
        [ln, i] = sort(ln);            L = L(i);
        [mn, j] = sort(mn, 'descend'); M = M(j);
        K = max(ln);                                       % middle level (LEI_K = MEI_K)
        lf = regexprep({L.name}, '\.png$', '');
        mf = regexprep({M.name}, '\.png$', '');
        if any(mn == K), pairs(end+1, :) = {sprintf('LEI_%d', K), sprintf('MEI_%d', K)}; end
        files = [lf, mf(mn ~= K)].';
        t = nan(1, numel(files));
        lev.source = 'file names';
    end

    % ---- full paths; every file must exist ----
    paths = cell(numel(files), 1);
    for i = 1:numel(files)
        f = files{i};
        [~, nm, ext] = fileparts(f);
        if isempty(ext), ext = '.png'; end
        paths{i} = fullfile(d, [nm ext]);
        files{i} = nm;
        if ~isfile(paths{i})
            error('morph userloop: image not found: %s', paths{i});
        end
    end
    if numel(unique(files)) < numel(files)
        error('morph userloop: the same image is listed twice in the level list.');
    end

    % ---- the shared middle images should be identical ----
    for p = 1:size(pairs, 1)
        a = fullfile(d, [pairs{p, 1} '.png']);
        b = fullfile(d, [pairs{p, 2} '.png']);
        if isfile(a) && isfile(b) && ~isequal(imread(a), imread(b))
            warning('morph userloop: %s and %s are not identical; showing %s as the middle level.', ...
                pairs{p, 1}, pairs{p, 2}, pairs{p, 1});
        end
    end

    lev.file  = files(:).';
    lev.path  = paths(:).';
    lev.t     = t;
    lev.level = 1:numel(files);
end

function [plan, pass] = makePlan(nLev, R, perTrial, noRepeat)
% Passes of all levels in random order, one after another, cut into trials.
    nTrials = ceil(nLev * R / perTrial);
    seq = zeros(1, 0);  ps = zeros(1, 0);  p = 0;
    while numel(seq) < nTrials * perTrial
        p = p + 1;
        perm = randperm(nLev);
        if noRepeat && nLev > 1 && ~isempty(seq) && perm(1) == seq(end)
            perm([1 2]) = perm([2 1]);            % no level twice in a row across passes
        end
        seq = [seq, perm];                         %#ok<AGROW>
        ps  = [ps, p * ones(1, nLev)];             %#ok<AGROW>
    end
    seq  = seq(1:nTrials * perTrial);
    ps   = ps(1:nTrials * perTrial);
    plan = reshape(seq, perTrial, nTrials).';      % row = trial, column = position
    pass = reshape(ps,  perTrial, nTrials).';
end
