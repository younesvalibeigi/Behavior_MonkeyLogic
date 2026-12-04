function [taskobject, timingfile, trialholder] = stimulus_show20img_userloop(MLConfig, TrialRecord) %#ok<INUSL>
% (MonkeyLogic calls userloop(MLConfig, TrialRecord); TrialRecord is a handle
%  object, so changes to TrialRecord.User persist without being returned.)
% STIMULUS_SHOW20IMG_USERLOOP  RF-mapping trials built at run time.
%
%   Replaces rf_mapping_10X10_blackWhite_20img.txt + stim_rf_seq_10X10_BW.txt.
%   Runs the timing file stimulus_show20img.m.
%
%   How the plan is built (once, at the first call):
%     * One PASS = all 2*grid_N^2 images (grid_N^2 black, then grid_N^2 white).
%       The black images are shuffled, the white images are shuffled
%       separately, and they are interleaved  black, white, black, white ...
%       (the same alternation as the old stim_rf_seq file; trials always
%       start with a black image).
%     * A pass is cut into trials of img_per_trial images (200/20 = 10 trials).
%     * redundancy = number of passes (10 passes -> 100 trials).
%       Every pass is a fresh shuffle, so stopping early leaves every image
%       with (almost) the same number of repeats.
%
%   During the session:
%     * A trial that ends with TrialError ~= 0 is repeated (same images, same
%       order) until the monkey completes it. The task stops after the last
%       planned trial has been completed correctly (the timing file calls
%       escape_screen).
%     * Turn OFF MonkeyLogic's own "repeat error trials" option; this
%       userloop already handles repeats.
%
%   What is saved in the .bhv2 (per trial, through bhv_variable in
%   stimulus_show20img.m, read back as beh(t).UserVars.<name>):
%       image_ids         the 20 image ids in presentation order (1..N^2 black,
%                         N^2+1..2N^2 white; index = row + N*(col-1))
%       rf_grid_N, rf_full_size_deg, rf_redundancy, rf_center, rf_pxperdeg,
%       rf_pass, rf_plan_trial, rf_attempt, rf_plan_seed
%
%   Load this file in MonkeyLogic the same way as dms4_userloop.m.

    % =====================================================================
    % SETTINGS - edit here (these cannot be editable variables)
    % =====================================================================
    grid_N          = 10;              % the grid is grid_N x grid_N squares
    redundancy      = 10;              % presentations of each image (passes)
    img_per_trial   = 20;              % images shown in one trial
    rf_center       = [-5.0 -1.5];     % [x y] deg, center of the image (as 'rf' in txtMaker)
    fix_pos         = [0 0];           % [x y] deg, fixation point
    grids_full_size = 10;              % deg, side of the whole grid (20 -> each square 2 x 2 deg)
    pxperdeg        = 36.039;          % pixels per degree of your setup
    img_name_fmt    = 'rf_%dX%d_%02d.png';   % rf_<N>X<N>_<id>.png
    timingfile      = 'stimulus_show20img';  % timing file that runs each trial
    % =====================================================================

    % MonkeyLogic reads the timing file with fileread, which needs the extension
    % (and finds it faster with the full path)
    tf = which([timingfile '.m']);
    if isempty(tf), tf = [timingfile '.m']; end
    timingfile = tf;

    trialrecord = TrialRecord;     % same handle object, lower-case name used below
    trialholder = [];              % not used here

    if ~isstruct(trialrecord.User), trialrecord.User = struct(); end

    % ---------- build the plan once ----------
    if ~isfield(trialrecord.User, 'rf_plan')
        plan = makePlan(grid_N, redundancy, img_per_trial);
        trialrecord.User.rf_plan = plan;
        fprintf(['[RF mapping] plan ready: %d trials x %d images (%d passes), ' ...
                 'seed %d\n'], plan.nTrials, img_per_trial, redundancy, plan.seed);
    end
    plan = trialrecord.User.rf_plan;

    % ---------- outcome of the previous trial ----------
    % Only act when a new trial has finished since the last call, so calling
    % this function twice for the same trial does not skip anything.
    n_done = numel(trialrecord.TrialErrors);
    if n_done > plan.n_resolved
        if trialrecord.TrialErrors(end) == 0
            plan.cur = plan.cur + 1;                      % correct: next trial
        else
            plan.n_failed(plan.cur) = plan.n_failed(plan.cur) + 1;   % repeat it
        end
        plan.n_resolved = n_done;
    end

    % safety: if called after the last trial was completed, show it again
    % (the timing file normally ends the task before this can happen)
    if plan.cur > plan.nTrials
        plan.cur = plan.nTrials;
        fprintf('[RF mapping] all planned trials are complete.\n');
    end

    % ---------- the trial to run ----------
    cur = plan.cur;
    ids = plan.ids(cur, :);
    attempt = plan.n_failed(cur) + 1;

    img_px = grids_full_size * pxperdeg;       % pic() sizes are in pixels
    taskobject = cell(1, 1 + img_per_trial);
    taskobject{1} = sprintf('fix(%.2f,%.2f)', fix_pos(1), fix_pos(2));
    for k = 1:img_per_trial
        taskobject{k+1} = sprintf('pic(%s,%.2f,%.2f,%.2f,%.2f)', ...
            sprintf(img_name_fmt, grid_N, grid_N, ids(k)), ...
            rf_center(1), rf_center(2), img_px, img_px);
    end

    % ---------- what the timing file will save with bhv_variable ----------
    trialrecord.User.rf_bhv_vars = { ...
        'image_ids',        ids, ...
        'rf_grid_N',        grid_N, ...
        'rf_full_size_deg', grids_full_size, ...
        'rf_redundancy',    redundancy, ...
        'rf_center',        rf_center, ...
        'rf_pxperdeg',      pxperdeg, ...
        'rf_pass',          plan.pass(cur), ...
        'rf_plan_trial',    cur, ...
        'rf_attempt',       attempt, ...
        'rf_plan_seed',     plan.seed};
    trialrecord.User.rf_pxperdeg      = pxperdeg;
    trialrecord.User.rf_plan_trial    = cur;
    trialrecord.User.rf_is_last_trial = (cur == plan.nTrials);

    trialrecord.User.rf_plan = plan;
    fprintf('[RF mapping] trial %d/%d (pass %d/%d), attempt %d\n', ...
        cur, plan.nTrials, plan.pass(cur), redundancy, attempt);
end

% =========================================================================
function plan = makePlan(grid_N, redundancy, img_per_trial)
% Rows of plan.ids = trials, columns = presentation order inside the trial.
    nStim    = grid_N^2;
    nPerPass = 2 * nStim;
    if mod(nPerPass, img_per_trial) ~= 0
        error('stimulus_show20img_userloop:plan', ...
            '2*grid_N^2 = %d images per pass is not divisible by img_per_trial = %d.', ...
            nPerPass, img_per_trial);
    end
    trialsPerPass = nPerPass / img_per_trial;

    % own random stream: does not touch the global stream used elsewhere,
    % and the seed is saved with every trial so the plan can be reproduced
    seed = mod(floor(now * 86400 * 1000), 2^31 - 1);
    s = RandStream('mt19937ar', 'Seed', seed);

    ids = zeros(redundancy * trialsPerPass, img_per_trial);
    for r = 1:redundancy
        b = randperm(s, nStim);                 % black: 1 .. N^2
        w = nStim + randperm(s, nStim);         % white: N^2+1 .. 2N^2
        seq = reshape([b; w], 1, []);           % b1 w1 b2 w2 ...
        rows = (r-1) * trialsPerPass + (1:trialsPerPass);
        ids(rows, :) = reshape(seq, img_per_trial, trialsPerPass).';
    end

    plan = struct();
    plan.ids        = ids;
    plan.pass       = repelem(1:redundancy, trialsPerPass);
    plan.nTrials    = size(ids, 1);
    plan.cur        = 1;                         % plan trial to run now
    plan.n_resolved = 0;                         % finished trials already processed
    plan.n_failed   = zeros(1, plan.nTrials);    % failed attempts per plan trial
    plan.seed       = seed;
end
