function [C,timingfile,userdefined_trialholder] = dms5_userloop(MLConfig,TrialRecord)

C = [];
timingfile = 'dms5.m';
userdefined_trialholder = '';

% Parameters of ProgressiveDistractorContrast
persistent num_contrast_levels contrast_levels
num_contrast_levels = 100;%100;%125;%150; %200;
contrast_levels = [50 num_contrast_levels];

% Parameters for StaircaseContrast
persistent staircase_level staircase_correct staircase_total
if isempty(staircase_level)
    staircase_level    = 40;   % starting contrast (%)
    staircase_correct  = 0;
    staircase_total    = 0;
end

% Parameters for CategoryBlockSwitch
persistent category_current category_valid_count category_start_applied
if isempty(category_current)
    category_current    = 1;   % 1 = conditions [1 2] active, 2 = conditions [3 4] active
    category_valid_count = 0;
    category_start_applied = false;
end

staircase_step       = 10;   % contrast increase per level-up
staircase_max        = 100;  % max contrast
staircase_threshold  = 0.8;  % accuracy required to advance
staircase_min_trials = 20;   % min trials at current level before advancing

% Pick the folder where your images are saved: <<<<<<<<<<<<<<<<<<<<<<<
%img_dir = 'C:\Users\yvalib\AppData\Roaming\MathWorks\MATLAB Add-Ons\Apps\NIMHMonkeyLogic22\task\Behavior_MonkeyLogic\17_Ned_training_1\natural_images';
img_dir = 'C:\Users\yvalib\AppData\Roaming\MathWorks\MATLAB Add-Ons\Apps\NIMHMonkeyLogic22\task\Behavior_MonkeyLogic\17_NED_Training\natural_images';
progressive_img_dir = 'C:\Users\yvalib\AppData\Roaming\MathWorks\MATLAB Add-Ons\Apps\NIMHMonkeyLogic22\task\Behavior_MonkeyLogic\17_NED_Training\progressive_images';
img_dir2 = 'C:\Users\yvalib\AppData\Roaming\MathWorks\MATLAB Add-Ons\Apps\NIMHMonkeyLogic22\task\Behavior_MonkeyLogic\17_NED_Training\synthetic_gratings_images';
img_dir3 = 'C:\Users\yvalib\AppData\Roaming\MathWorks\MATLAB Add-Ons\Apps\NIMHMonkeyLogic22\task\Behavior_MonkeyLogic\17_NED_Training\synthetic_img_alexnet_relu3_2026-07-11_11-52-23';
img_dir4 = 'C:\Users\yvalib\AppData\Roaming\MathWorks\MATLAB Add-Ons\Apps\NIMHMonkeyLogic22\task\Behavior_MonkeyLogic\17_NED_Training\synthetic_img_biggan_alexnet_conv3_2026-10-02_17-29-29';
% Stimulus levels (dms5): ONE folder that contains EITHER
%   LEI_0 ... LEI_K and MEI_0 ... MEI_K   (morph levels;            LEI_K = MEI_K = middle)
%   cir_0 ... cir_K and rad_0 ... rad_K   (circular / radial noise; cir_K = rad_K = middle)
% The type (LEI/MEI or cir/rad) and num_morph (= K+1) are read from the file names.
stim_dir = 'C:\Users\yvalib\AppData\Roaming\MathWorks\MATLAB Add-Ons\NIMHMonkeyLogic20x2E4@2.4.2\task\Behavior_MonkeyLogic\18_NED_MorphLevels\261203_a_1126_morphs_42_n9'; % <<<<<<<<<<<<<<<<<<<<<<<
persistent stim_info
if isempty(stim_info) || ~strcmp(stim_info.dir, stim_dir)
    stim_info = detect_stim_levels(stim_dir);
end
morph_dir = stim_info.dir;
num_morph = stim_info.num_morph;   % number of LEI (or cir) images: index 0..num_morph-1
stimA = stim_info.A;               % 'LEI' or 'cir'  (sample category 1, conditions 1-2 of every level)
stimB = stim_info.B;               % 'MEI' or 'rad'  (sample category 2, conditions 3-4 of every level)
TrialRecord.User.dms5_info = stim_info;   % read by userplot_dms5
% The very first call to this userloop function is made before a task
% starts and it is for retrieving the name(s) of the timing file(s).
% We will return without determining the trial condition for the first call.
persistent FirstCall
if isempty(FirstCall), FirstCall = true; return, end


% choose A/B ONCE per session
persistent img1 img2 empty img3 img4 initialized 
persistent prog_img1 prog_img2 prog_level
if isempty(initialized), initialized = false; end

if ~initialized
    idx = randperm(800,2);
    idx = [112 117];%[201 205];%[621 623];%[173 125];%[29 54];%[164 179];%[372 665];
    %img1 = fullfile(img_dir, sprintf('nat_%03d.png', idx(1)));
    %img2 = fullfile(img_dir, sprintf('nat_%03d.png', idx(2)));
    empty = fullfile(img_dir, 'empty.png');
    %img3 = fullfile(img_dir, sprintf('nat_%03d.png', idx(3)));
    %img4 = fullfile(img_dir, sprintf('nat_%03d.png', idx(4)));

    % Gratings
    %img1 = fullfile(img_dir2, sprintf('cir0.png'));
    %img2 = fullfile(img_dir2, sprintf('rad0.png'));

    % Synthetic XDream
    idx_syn = 8;%54;%2; %95
    %img1 = fullfile(img_dir2, sprintf('lei_%03d.png', idx_syn));
    %img2 = fullfile(img_dir2, sprintf('mei_%03d.png', idx_syn));
    %img1 = fullfile(img_dir3, sprintf('%d_LEI.png', idx_syn));
    %img2 = fullfile(img_dir3, sprintf('%d_MEI.png', idx_syn));

     % Synthetic BigGan
    idx_syn = 56;%36;%52;
    %img1 = fullfile(img_dir4, sprintf('%d_LEI.png', idx_syn));
    %img2 = fullfile(img_dir4, sprintf('%d_MEI.png', idx_syn));

    % Level endpoints (dms5): img1 = LEI_0 (or cir_0), img2 = MEI_0 (or rad_0)
    img1 = fullfile(morph_dir, sprintf('%s_0.png', stimA));
    img2 = fullfile(morph_dir, sprintf('%s_0.png', stimB));




    % Make 100 progressive distractor images:
    % level 1   = empty
    % level 100 = full image
    
    if ~exist(progressive_img_dir, 'dir')
        mkdir(progressive_img_dir);
    end
    delete(fullfile(progressive_img_dir, '*'));
    % Make num_contrast_levels progressive distractor images and overwrite old ones
    prog_img1 = make_progressive_images(img1, empty, num_contrast_levels, fullfile(progressive_img_dir, 'img1'));
    prog_img2 = make_progressive_images(img2, empty, num_contrast_levels, fullfile(progressive_img_dir, 'img2'));

    % Start all 4 base conditions at level 1
    prog_level = ones(1,4)*contrast_levels(1);
    
    % End initialization
    TrialRecord.User.initalCond = true;
    initialized = true;
else
    TrialRecord.User.initalCond = false;
end

fix = [0 3];
sample_pos = [-4+fix(1) -3+fix(2)];%[-3 -3];
pxperdeg = 36.039;
sample_size = [8 8]*pxperdeg;
spos_x = 10; % Saccade position
spos_y = fix(2);
ch_size = [8 8]*pxperdeg;

% The code below selects a condition randomly according to the trial
% frequencies
% repeats error trials immediately.

% TrialRecord.CurrentTrialNumber of the n-th trial is (n-1) in the userloop.
%persistent cond
persistent cond_single cond_double cond_progressive
persistent cond_morph morph_pool morph_set_count
persistent cond_ms ms_state        % dms5: microstimulation tables and round state
if isempty(morph_set_count), morph_set_count = 0; end
if 0==TrialRecord.CurrentTrialNumber  % run only once
    % Conditions = {cond_num, frequency, block_num, fix, sample, sample_pos,
    % sample_size, target, target_pos, target_size, distractor, distractor_pos, distractor_size}
    first_cond = {  1, 1, 1, fix, img1, sample_pos, sample_size, img1, [-spos_x spos_y], ch_size, img2, [spos_x spos_y],  ch_size};

    Conditions_doubleChoice = {  1, 1, 1, fix, img1, sample_pos, sample_size, img1, [-spos_x spos_y], ch_size, img2, [spos_x spos_y],  ch_size; 
                    2, 1, 1, fix, img1, sample_pos, sample_size, img1, [spos_x spos_y], ch_size,  img2, [-spos_x spos_y],  ch_size;
                    3, 1, 1, fix, img2, sample_pos, sample_size, img2, [-spos_x spos_y], ch_size,  img1, [spos_x spos_y],  ch_size;
                    4, 1, 1, fix, img2, sample_pos, sample_size, img2, [spos_x spos_y], ch_size,  img1, [-spos_x spos_y],  ch_size;
                    };
    Conditions_singleChoice = {  1, 1, 1, fix, img1, sample_pos, sample_size, img1, [-spos_x spos_y], ch_size, empty, [spos_x spos_y],  ch_size; 
                    2, 1, 1, fix, img1, sample_pos, sample_size, img1, [spos_x spos_y], ch_size,  empty, [-spos_x spos_y],  ch_size;
                    3, 1, 1, fix, img2, sample_pos, sample_size, img2, [-spos_x spos_y], ch_size,  empty, [spos_x spos_y],  ch_size;
                    4, 1, 1, fix, img2, sample_pos, sample_size, img2, [spos_x spos_y], ch_size,  empty, [-spos_x spos_y],  ch_size;
                    };

    % Morph-level conditions (double choice). Target/distractor are always LEI_0 (img1) / MEI_0 (img2).
    % 1,2: sample LEI_0 | 3,4: sample MEI_0 | 5,6: LEI_1 | 7,8: MEI_1 | ... | 13,14: LEI_3 | 15,16: MEI_3
    % Odd condition = target on the left, even = target on the right (same as conditions 1-4)
    Conditions_morphLevels = cell(4*num_morph, 13);
    c = 0;
    for k = 0:num_morph-1
        lei_k = fullfile(morph_dir, sprintf('%s_%d.png', stimA, k));   % LEI_k or cir_k
        mei_k = fullfile(morph_dir, sprintf('%s_%d.png', stimB, k));   % MEI_k or rad_k
        c = c+1; Conditions_morphLevels(c,:) = { c, 1, 1, fix, lei_k, sample_pos, sample_size, img1, [-spos_x spos_y], ch_size, img2, [spos_x spos_y],  ch_size};
        c = c+1; Conditions_morphLevels(c,:) = { c, 1, 1, fix, lei_k, sample_pos, sample_size, img1, [spos_x spos_y], ch_size,  img2, [-spos_x spos_y],  ch_size};
        c = c+1; Conditions_morphLevels(c,:) = { c, 1, 1, fix, mei_k, sample_pos, sample_size, img2, [-spos_x spos_y], ch_size, img1, [spos_x spos_y],  ch_size};
        c = c+1; Conditions_morphLevels(c,:) = { c, 1, 1, fix, mei_k, sample_pos, sample_size, img2, [spos_x spos_y], ch_size,  img1, [-spos_x spos_y],  ch_size};
    end
    
 
    % Here pick the right set of condition for your task
    %cond = Conditions_singleChoice; % Conditions_doubleChoice % <<<<<<<<<<<<<<<<<<<<<<<<<<<
    cond_single = Conditions_singleChoice;
    cond_double = Conditions_doubleChoice;
    cond_morph = Conditions_morphLevels;

    % ---- dms5: microstimulation tables ----
    % Every morph-level condition c (1..4*num_morph) exists as
    %   control 100+c (no stimulation), monopolar 200+c (TTL 1), bipolar 300+c (TTL 2).
    % Column 14 = stimulation type: 0 control, 1 monopolar, 2 bipolar.
    % Half of every round is control:
    %   'Monopolar'           = control + monopolar            (2 x 4*num_morph conditions)
    %   'Bipolar'             = control + bipolar              (2 x 4*num_morph conditions)
    %   'MonopolarAndBipolar' = 2 x control + monopolar + bipolar (4 x 4*num_morph conditions)
    ms_control   = make_ms_table(Conditions_morphLevels, 100, 0);
    ms_monopolar = make_ms_table(Conditions_morphLevels, 200, 1);
    ms_bipolar   = make_ms_table(Conditions_morphLevels, 300, 2);
    cond_ms = struct();
    cond_ms.Monopolar           = [ms_control; ms_monopolar];
    cond_ms.Bipolar             = [ms_control; ms_bipolar];
    cond_ms.MonopolarAndBipolar = [ms_control; ms_control; ms_monopolar; ms_bipolar];
    ms_state = struct();
    ms_names = fieldnames(cond_ms);
    for m = 1:numel(ms_names)
        n_ms = size(cond_ms.(ms_names{m}), 1);
        ms_state.(ms_names{m}) = struct('pool', randperm(n_ms), 'pending', [], ...
            'round', 1, 'completed', 0, 'n', n_ms);
    end
end

% when all the conditions are used, end the task.
if isempty(cond_single)
    TrialRecord.NextBlock = -1;
    return
end

choice_type = TrialRecord.Editable.single_vs_double_choice;
if strcmp(choice_type, 'Single')
    cond = cond_single;
elseif strcmp(choice_type, 'Double')
    cond = cond_double;
end


% ---------- dms5: microstimulation experiment ----------
% When microstim_mode is not 'None' it OVERRIDES single_vs_double_choice,
% bias_correction and morph_presentation. Error trials (not 0/5) are repeated.
ms_mode = TrialRecord.Editable.microstim_mode;
if ~isempty(TrialRecord.TrialErrors) && ~strcmp(ms_mode, 'None')
    if ~isfield(cond_ms, ms_mode)
        error('microstim_mode must be ''None'', ''Monopolar'', ''Bipolar'' or ''MonopolarAndBipolar'' (now ''%s'').', ms_mode);
    end
    freq_ms = [TrialRecord.Editable.freq_morph0 TrialRecord.Editable.freq_morph1 ...
               TrialRecord.Editable.freq_morph2 TrialRecord.Editable.freq_morph3 TrialRecord.Editable.freq_morph4];
    [row_ms, ms_state.(ms_mode)] = pick_microstim_condition(cond_ms.(ms_mode), ms_state.(ms_mode), ...
        TrialRecord.Editable.microstim_presentation, TrialRecord, ms_mode, freq_ms);
    st_ms = ms_state.(ms_mode);
    TrialRecord.NextBlock     = row_ms{3};
    TrialRecord.NextCondition = row_ms{1};
    TrialRecord.User.cond     = row_ms;
    TrialRecord.User.ms_status = sprintf('%s: round %d (%d/%d done)', ms_mode, st_ms.round, ...
        st_ms.completed - (st_ms.round - 1)*st_ms.n, st_ms.n);
    TrialRecord.User.trial_info = make_trial_info(row_ms, stim_info, ms_mode, st_ms.round);
    return
end

% The first trial: Familiarization:
if isempty(TrialRecord.TrialErrors)
    TrialRecord.NextBlock = first_cond{1, 3}; % block number
    TrialRecord.NextCondition = first_cond{1,1};  % condition number
    TrialRecord.User.cond = first_cond(1,1:end);

% From the second trial the DMS task starts
elseif 0==TrialRecord.TrialErrors(end) || 5==TrialRecord.TrialErrors(end) || 9==TrialRecord.TrialErrors(end) % TrialRecord.TrialErrors is empty at the beginning.
    % Print the total number of trials (wrong and correct)
    total_valid = sum(TrialRecord.TrialErrors == 0 | TrialRecord.TrialErrors == 5);
    fprintf('total: %d, ', total_valid);
    
    % Userloop does not need the block and condition numbers. This is just
    % for your record keeping.
%     TrialRecord.NextBlock = cond{1,1};      % block number
%     TrialRecord.NextCondition = cond{1,2};  % condition number
%     TrialRecord.User.cond = cond(1,3:end);
%     cond(1,:) = [];                         % remove the used condition

    

    

    % % Choose which regime to use, single vs double choice
    % choice_type = TrialRecord.Editable.single_vs_double_choice;
    % if strcmp(choice_type, 'Single')
    %     cond = cond_single;
    % elseif strcmp(choice_type, 'Double')
    %     cond = cond_double;
    % end
    
    % Morph levels: if 'None', use bias_correction (dms3 behaviour); otherwise use the morph-level conditions
    morph_presentation = TrialRecord.Editable.morph_presentation;
    if strcmp(morph_presentation, 'None')

    % Defining which algorithm for bias correction
    bias_correction_type = TrialRecord.Editable.bias_correction;
    if strcmp(bias_correction_type, 'None') % show each condition randomly
        disp('-')
    
        % Randomly pick a condition
        %idx_cond = randi(num_cond);
        % older code: use fixed frequencies
        %freq = cell2mat(cond(:,2));   % extract frequency column
        % New code: use editable frequencies
        freq = [TrialRecord.Editable.freq_morph0 TrialRecord.Editable.freq_morph1 TrialRecord.Editable.freq_morph2 TrialRecord.Editable.freq_morph3 TrialRecord.Editable.freq_morph4];
        % Only keep the freq for defined conditions
        freq = freq(1:size(cond,1));
    
        prob = freq / sum(freq);      % normalize to probabilities
        idx_cond = find(rand <= cumsum(prob), 1, 'first');

        TrialRecord.NextBlock = cond{idx_cond, 3}; % block number
        TrialRecord.NextCondition = cond{idx_cond,1};  % condition number
        TrialRecord.User.cond = cond(idx_cond,1:end);
        
    elseif strcmp(bias_correction_type, 'AdaptiveBiasCorrection')
        % Adaptive bias-correction sampling
        window_n = 80; % on average 8 sample per condition
        idx_cond = pick_condition_adaptive_bias(cond, TrialRecord, window_n);

        TrialRecord.NextBlock = cond{idx_cond, 3}; % block number
        TrialRecord.NextCondition = cond{idx_cond,1};  % condition number
        TrialRecord.User.cond = cond(idx_cond,1:end);

     elseif strcmp(bias_correction_type, 'EMA_AdaptiveBiasCorrection')
        [idx_cond, prob] = pick_condition_EMA_adaptive_bias(cond, TrialRecord);

        TrialRecord.User.bias_prob = prob;

        TrialRecord.NextBlock = cond{idx_cond, 3};
        TrialRecord.NextCondition = cond{idx_cond,1};
        TrialRecord.User.cond = cond(idx_cond,1:end);

    elseif strcmp(bias_correction_type, 'BlockwiseAdaptiveBiasCorrection')
        % Recalculate probabilities after every window_n valid trials
        window_n = 80;
    
        [idx_cond, prob] = pick_condition_blockwise_adaptive_bias( ...
            cond, TrialRecord, window_n);
    
        % Save probabilities in the main TrialRecord structure
        TrialRecord.User.bias_prob = prob;

        TrialRecord.NextBlock = cond{idx_cond, 3}; % block number
        TrialRecord.NextCondition = cond{idx_cond,1};  % condition number
        TrialRecord.User.cond = cond(idx_cond,1:end);


    elseif strcmp(bias_correction_type, 'ProgressiveDistractorContrast')


        % Last trial outcome
        conditions = TrialRecord.ConditionsPlayed;
        errors     = TrialRecord.TrialErrors;
        valid_idx = find((errors == 0 | errors == 5 | errors == 9) & conditions >= 1 & conditions <= 4);
        conditions = conditions(valid_idx);
        errors = errors(valid_idx);


        % If last trial was not familiarization, update the previous condition level
        if errors(end) == 9 || isempty(cond_progressive)
            cond_progressive = cond_single;
            
            cond_progressive{1, 11} = prog_img2{prog_level(1)};
            cond_progressive{2, 11} = prog_img2{prog_level(1)};
            
            cond_progressive{3, 11} = prog_img1{prog_level(1)};
            cond_progressive{4, 11} = prog_img1{prog_level(1)};
            

        elseif errors(end) == 0 && valid_idx(end) == numel(TrialRecord.TrialErrors)  % dms5: the last trial itself (not one before a microstim block)
            last_cond = conditions(end);
            % Make sure you did not reach the last level
            if prog_level(last_cond) <  contrast_levels(2) %num_contrast_levels
                % Update the level for the last condition
                prog_level(last_cond) = prog_level(last_cond) + 1;
                
                % Update the distractor for the last condition
                if last_cond == 1 || last_cond == 2
                   cond_progressive{last_cond, 11} =  prog_img2{prog_level(last_cond)};
                elseif last_cond == 3 || last_cond ==4
                    cond_progressive{last_cond, 11} =  prog_img1{prog_level(last_cond)};
                end
            end
        end
        
        % Check which conditinos are updated
        disp(['contrast levels: ' num2str(prog_level(1)) ', ' num2str(prog_level(2)) ', ' num2str(prog_level(3)) ', ' num2str(prog_level(4))])

        % Randomly choose one conditions
        % freq = [1 1 1 1];

        % Give higher probability to conditions with lower progress level
        freq = max(prog_level) - prog_level + 1;
        % If one condition has a lower prog_level, it means the monkey is doing worse on it.
        % max(prog_level) - prog_level + 1 gives that weaker condition a higher weight.
        % So weaker conditions are shown more often, and stronger ones less often.
        % This helps all four conditions progress more evenly.
    
        prob = freq / sum(freq);      % normalize to probabilities
        idx_cond = find(rand <= cumsum(prob), 1, 'first');
        
        % find the condition(s) with the lowest progress level
        % randomly choose only among them
        %min_level = min(prog_level);
        %candidate_conds = find(prog_level == min_level);
        %disp(candidate_conds)
        %idx_cond = candidate_conds(randi(length(candidate_conds)));

        TrialRecord.NextBlock = cond_progressive{idx_cond, 3}; % block number
        TrialRecord.NextCondition = cond_progressive{idx_cond,1};  % condition number
        TrialRecord.User.cond = cond_progressive(idx_cond,1:end);
    
    elseif strcmp(bias_correction_type, 'ManualContrast')
        % Distractor contrast is set directly from the 'manual_contrast_level'
        % editable (1-100), updated live from the GUI each trial.
        manual_level = round(TrialRecord.Editable.manual_contrast_level);
        manual_level = max(1, min(num_contrast_levels, manual_level));  % clamp to valid range
        fprintf('ManualContrast: level %d\n', manual_level);   % <-- ends the line
    
        cond_manual = cond_single;
        cond_manual{1,11} = prog_img2{manual_level};
        cond_manual{2,11} = prog_img2{manual_level};
        cond_manual{3,11} = prog_img1{manual_level};
        cond_manual{4,11} = prog_img1{manual_level};
    
        idx_cond = randi(4);
    
        TrialRecord.NextBlock     = cond_manual{idx_cond, 3};
        TrialRecord.NextCondition = cond_manual{idx_cond,1};
        TrialRecord.User.cond     = cond_manual(idx_cond,1:end);
    
        TrialRecord.User.manual_contrast_level = manual_level;   % for logging/inspection
    
    elseif strcmp(bias_correction_type, 'StaircaseContrast')

        % Update staircase counters based on the outcome of the trial just completed
        if ~isempty(TrialRecord.TrialErrors)
            last_err  = TrialRecord.TrialErrors(end);
            last_cond = TrialRecord.ConditionsPlayed(end);
            if (last_err == 0 || last_err == 5) && last_cond >= 1 && last_cond <= 4
                staircase_total = staircase_total + 1;
                if last_err == 0
                    staircase_correct = staircase_correct + 1;
                end
            end
        end

        % Check whether performance at the current level is good enough to advance
        if staircase_total >= staircase_min_trials
            acc = staircase_correct / staircase_total;
            if acc >= staircase_threshold && staircase_level < staircase_max
                staircase_level = min(staircase_level + staircase_step, staircase_max);
                staircase_correct = 0;
                staircase_total   = 0;
                fprintf('Staircase: advancing to %d%% contrast (acc was %.2f)\n', staircase_level, acc);
            else
                fprintf('Staircase: holding at %d%% contrast (acc %.2f, n=%d)\n', staircase_level, acc, staircase_total);
            end
        end

        % Apply the current contrast level to the distractor in all 4 conditions
        cond_staircase = cond_single;
        cond_staircase{1,11} = prog_img2{staircase_level};
        cond_staircase{2,11} = prog_img2{staircase_level};
        cond_staircase{3,11} = prog_img1{staircase_level};
        cond_staircase{4,11} = prog_img1{staircase_level};

        % Equal-frequency condition selection (this mode targets contrast, not side/stim bias)
        idx_cond = randi(4);

        TrialRecord.NextBlock     = cond_staircase{idx_cond, 3};
        TrialRecord.NextCondition = cond_staircase{idx_cond,1};
        TrialRecord.User.cond     = cond_staircase(idx_cond,1:end);

        TrialRecord.User.staircase_level = staircase_level;   % for logging/inspection
    
    elseif strcmp(bias_correction_type, 'CategoryBlockSwitch')
        disp('-')

        category_block_size = TrialRecord.Editable.category_block_size;
        % Initialize the start category
        if ~category_start_applied
            category_current = TrialRecord.Editable.category_start;
            category_start_applied = true;
        end

        % category 1 -> conditions [1 2], category 2 -> conditions [3 4]
        if category_current == 1
            active_conds = [1 2];
        else
            active_conds = [3 4];
        end

        % Update counter based on the outcome of the trial just completed,
        % only if it belonged to the currently active category
        if ~isempty(TrialRecord.TrialErrors)
            last_err  = TrialRecord.TrialErrors(end);
            last_cond = TrialRecord.ConditionsPlayed(end);
            if (last_err == 0 || last_err == 5) && ismember(last_cond, active_conds)
                category_valid_count = category_valid_count + 1;
            end
        end

        % Switch category once threshold is reached
        if category_valid_count >= category_block_size
            category_current = 3 - category_current;  % toggles 1<->2
            category_valid_count = 0;
            if category_current == 1
                active_conds = [1 2];
            else
                active_conds = [3 4];
            end
            fprintf('CategoryBlockSwitch: switching to conditions [%d %d]\n', active_conds(1), active_conds(2));
        end

        idx_cond = active_conds(randi(2));

        TrialRecord.NextBlock = cond{idx_cond, 3};
        TrialRecord.NextCondition = cond{idx_cond,1};
        TrialRecord.User.cond = cond(idx_cond,1:end);

        TrialRecord.User.category_current = category_current;      % for logging/inspection
        TrialRecord.User.category_valid_count = category_valid_count;
    end

    else % Morph levels
        num_cond_morph = size(cond_morph, 1);
        if strcmp(morph_presentation, 'Random')
            % Randomly pick one morph-level condition
            idx_cond = randi(num_cond_morph);

        elseif strcmp(morph_presentation, 'RandomWithoutReplacement')
            % Every condition once (random order), then refill the pool
            if isempty(morph_pool)
                if morph_set_count > 0
                    fprintf('set %d is complete\n', morph_set_count);
                end
                morph_set_count = morph_set_count + 1;
                morph_pool = randperm(num_cond_morph);
            end
            idx_cond = morph_pool(1);
            morph_pool(1) = [];
        elseif strcmp(morph_presentation, 'ManualFrequency')
            % One frequency per morph condition, read live from the editables.
            % freq_morphK = [LEI_K-left LEI_K-right MEI_K-left MEI_K-right]
            % -> conditions 4K+1 .. 4K+4
            freq_morph = [TrialRecord.Editable.freq_morph0 TrialRecord.Editable.freq_morph1 ...
                          TrialRecord.Editable.freq_morph2 TrialRecord.Editable.freq_morph3 ...
                          TrialRecord.Editable.freq_morph4];
            if numel(freq_morph) < num_cond_morph
                error('ManualFrequency: %d frequencies given but %d morph conditions exist', ...
                      numel(freq_morph), num_cond_morph);
            end
            freq_morph = freq_morph(1:num_cond_morph);
            freq_morph(freq_morph < 0) = 0;           % negative values -> never shown
            if sum(freq_morph) == 0
                error('ManualFrequency: all frequencies are zero');
            end
            prob_morph = freq_morph / sum(freq_morph);
            idx_cond = find(rand <= cumsum(prob_morph), 1, 'first');
            if isempty(idx_cond)                      % rounding safety on the last bin
                idx_cond = find(freq_morph > 0, 1, 'last');
            end
        else
            error('Unknown morph_presentation: %s', morph_presentation);
        end
        fprintf('morph cond %d\n', idx_cond);

        TrialRecord.NextBlock = cond_morph{idx_cond, 3};
        TrialRecord.NextCondition = cond_morph{idx_cond,1};
        TrialRecord.User.cond = cond_morph(idx_cond,1:end);
    end


else % if the monkey break fixation or fail to choose a choice, repeat previous condition
    %idx_cond = TrialRecord.ConditionsPlayed(end);
    %TrialRecord.NextBlock = cond_progressive{idx_cond, 3}; % block number
    %TrialRecord.NextCondition = cond_progressive{idx_cond,1};  % condition number
    %TrialRecord.User.cond = cond_progressive(idx_cond,1:end);

    idx_cond = TrialRecord.ConditionsPlayed(end);
    % Guard (dms5): the previous condition may not exist in the current table:
    % a microstimulation condition (101-400) after switching microstim_mode to 'None',
    % or a morph condition (>4) after switching morph_presentation to 'None'
    if ~strcmp(TrialRecord.Editable.morph_presentation, 'None')
        n_now = size(cond_morph, 1);
    else
        n_now = size(cond, 1);
    end
    if idx_cond > n_now
        new_idx = randi(n_now);
        fprintf('Previous condition %d not in current table -> picking condition %d\n', idx_cond, new_idx);
        idx_cond = new_idx;
    end

    if ~strcmp(TrialRecord.Editable.morph_presentation, 'None')
        TrialRecord.NextBlock = cond_morph{idx_cond, 3};
        TrialRecord.NextCondition = cond_morph{idx_cond,1};
        TrialRecord.User.cond = cond_morph(idx_cond,1:end);
    elseif strcmp(TrialRecord.Editable.bias_correction, 'ProgressiveDistractorContrast')
        if isempty(cond_progressive)   % dms5: switched to this mode right after an error trial
            cond_progressive = cond_single;
            cond_progressive{1, 11} = prog_img2{prog_level(1)};
            cond_progressive{2, 11} = prog_img2{prog_level(2)};
            cond_progressive{3, 11} = prog_img1{prog_level(3)};
            cond_progressive{4, 11} = prog_img1{prog_level(4)};
        end
        TrialRecord.NextBlock = cond_progressive{idx_cond, 3};
        TrialRecord.NextCondition = cond_progressive{idx_cond,1};
        TrialRecord.User.cond = cond_progressive(idx_cond,1:end);
    elseif strcmp(TrialRecord.Editable.bias_correction, 'ManualContrast')
        manual_level = round(TrialRecord.Editable.manual_contrast_level);
        manual_level = max(1, min(num_contrast_levels, manual_level));
    
        cond_manual = cond_single;
        cond_manual{1,11} = prog_img2{manual_level};
        cond_manual{2,11} = prog_img2{manual_level};
        cond_manual{3,11} = prog_img1{manual_level};
        cond_manual{4,11} = prog_img1{manual_level};
    
        TrialRecord.NextBlock     = cond_manual{idx_cond, 3};
        TrialRecord.NextCondition = cond_manual{idx_cond,1};
        TrialRecord.User.cond     = cond_manual(idx_cond,1:end);
    elseif strcmp(TrialRecord.Editable.bias_correction, 'StaircaseContrast')
        cond_staircase = cond_single;
        cond_staircase{1,11} = prog_img2{staircase_level};
        cond_staircase{2,11} = prog_img2{staircase_level};
        cond_staircase{3,11} = prog_img1{staircase_level};
        cond_staircase{4,11} = prog_img1{staircase_level};

        TrialRecord.NextBlock = cond_staircase{idx_cond, 3};
        TrialRecord.NextCondition = cond_staircase{idx_cond,1};
        TrialRecord.User.cond = cond_staircase(idx_cond,1:end);
    else
        TrialRecord.NextBlock = cond{idx_cond, 3};
        TrialRecord.NextCondition = cond{idx_cond,1};
        TrialRecord.User.cond = cond(idx_cond,1:end);
    end

end

% dms5: description of the trial that was just chosen (saved by the timing file)
TrialRecord.User.trial_info = make_trial_info(TrialRecord.User.cond, stim_info, 'None', 0);
if ~isfield(TrialRecord.User, 'ms_status'), TrialRecord.User.ms_status = ''; end
end


function idx_cond = pick_condition_adaptive_bias(cond, TrialRecord, window_n)
% Adaptive bias-correcting condition sampler for 4 conditions:
% 1 = A-left
% 2 = A-right
% 3 = B-left
% 4 = B-right
%
% Uses only trial errors 0 and 5 to compute performance.
% Reweights conditions to correct:
%   - side bias (left vs right)
%   - stimulus bias (A vs B)
%   - weak individual conditions
%
% Falls back gracefully when there is little data.

    num_cond = size(cond,1);

    % If not exactly 4 conditions, apply this to all morph levels
    % ================================ %
    % ====== Codes need to develp ==== %
    % ================================ %

    conditions = TrialRecord.ConditionsPlayed;
    errors     = TrialRecord.TrialErrors;

    % ------------------------------------------------------------
    % Settings
    % ------------------------------------------------------------
    %window_n   = 40;   % use last 40 valid (0/5) trials
    alpha_side = 0.8;  % strength of side-bias correction [0, 1] 0: no correction, 1: full correction
    alpha_stim = 0.8;  % strength of stimulus-bias correction
    alpha_ind  = 0.4;  % mild boost for weak individual conditions
    prob_floor = 0.10; % minimum probability per condition
    prob_ceil  = 0.40; % maximum probability per condition

    % ------------------------------------------------------------
    % Keep only valid trials for performance estimation
    % ------------------------------------------------------------
    valid_idx = find((errors == 0 | errors == 5) & conditions >= 1 & conditions <= 4);

    if isempty(valid_idx)
        % No history yet -> equal probability
        prob = ones(1,4) / 4;
        idx_cond = find(rand <= cumsum(prob), 1, 'first');
        disp(['Update prob: ' num2str(prob(1),'%.2f') ', ' num2str(prob(2),'%.2f') ', ' ...
                  num2str(prob(3),'%.2f') ', ' num2str(prob(4),'%.2f')])
        return
    end

    if numel(valid_idx) < window_n
        prob = ones(1,4) / 4;
        idx_cond = find(rand <= cumsum(prob), 1, 'first');
        disp(['Update prob: ' num2str(prob(1),'%.2f') ', ' num2str(prob(2),'%.2f') ', ' ...
                  num2str(prob(3),'%.2f') ', ' num2str(prob(4),'%.2f')])
        return
    end

    % Use recent valid trials only
    valid_idx = valid_idx(max(1, end-window_n+1):end);
   

    cond_hist = conditions(valid_idx);
    err_hist  = errors(valid_idx);

    % ------------------------------------------------------------
    % Per-condition performance with Laplace smoothing
    % perf(c) = (correct + 1) / (correct + wrong + 2)
    % so early estimates are stable and never NaN
    % ------------------------------------------------------------
    perf = zeros(1,4);

    for c = 1:4
        n_correct = sum(cond_hist == c & err_hist == 0);
        n_wrong   = sum(cond_hist == c & err_hist == 5);
        perf(c)   = (n_correct + 1) / (n_correct + n_wrong + 2);
    end

    % ------------------------------------------------------------
    % Marginal performance
    % 1=A-left, 2=A-right, 3=B-left, 4=B-right
    % ------------------------------------------------------------
    side_perf = [mean([perf(1), perf(3)]), ... % left
                 mean([perf(2), perf(4)])];    % right

    stim_perf = [mean([perf(1), perf(2)]), ... % A
                 mean([perf(3), perf(4)])];    % B

    % Weakness = 1 - performance
    side_need = 1 - side_perf;
    stim_need = 1 - stim_perf;
    ind_need  = 1 - perf;

    % Normalize needs around 1
    side_factor = side_need / mean(side_need);
    stim_factor = stim_need / mean(stim_need);
    ind_factor  = ind_need  / mean(ind_need);

    % Shrink toward 1 so correction is gradual
    % Avoid sudden big changes in condition frequencies, this creates gradual changes
    side_factor = 1 + alpha_side * (side_factor - 1);
    stim_factor = 1 + alpha_stim * (stim_factor - 1);
    ind_factor  = 1 + alpha_ind  * (ind_factor  - 1);

    % ------------------------------------------------------------
    % Build weights from side x stimulus x individual weakness
    % ------------------------------------------------------------
    % cond1 = A-left
    % cond2 = A-right
    % cond3 = B-left
    % cond4 = B-right

    % w = zeros(1,4);
    % w(1) = stim_factor(1) * side_factor(1) * ind_factor(1);
    % w(2) = stim_factor(1) * side_factor(2) * ind_factor(2);
    % w(3) = stim_factor(2) * side_factor(1) * ind_factor(3);
    % w(4) = stim_factor(2) * side_factor(2) * ind_factor(4);

    w = zeros(1,4);
    w(1) = 1 + alpha_stim*(stim_factor(1)-1) + alpha_side*(side_factor(1)-1);
    w(2) = 1 + alpha_stim*(stim_factor(1)-1) + alpha_side*(side_factor(2)-1);
    w(3) = 1 + alpha_stim*(stim_factor(2)-1) + alpha_side*(side_factor(1)-1);
    w(4) = 1 + alpha_stim*(stim_factor(2)-1) + alpha_side*(side_factor(2)-1);
    % keep weights positive
    w = max(w, 0.01);

    % Safety
    if any(~isfinite(w)) || all(w <= 0)
        w = ones(1,4);
    end

%if mod(TrialRecord.CurrentTrialNumber, window_n) == 0
        % Normalize
    prob = w / sum(w);

    % Apply probability floor and renormalize
    prob = apply_probability_floor(prob, prob_floor);
    prob = apply_probability_ceiling(prob, prob_ceil);

    % save the probabilities
    %TrialRecord.User.prob = prob;

    disp(['Update prob: ' num2str(prob(1),'%.2f') ', ' num2str(prob(2),'%.2f') ', ' ...
              num2str(prob(3),'%.2f') ', ' num2str(prob(4),'%.2f')])
%else
    %prob = TrialRecord.User.prob;
%end

    % Sample condition
    idx_cond = find(rand <= cumsum(prob), 1, 'first');

    if isempty(idx_cond)
        idx_cond = randi(4);
    end
end


function [idx_cond, prob] = pick_condition_EMA_adaptive_bias(cond, TrialRecord)
% EMA-based adaptive bias-correcting condition sampler for 4 conditions:
% 1 = A-left, 2 = A-right, 3 = B-left, 4 = B-right
%
% Uses a continuously-updated exponential moving average of per-condition
% accuracy (updated one trial at a time) instead of a fixed lookback
% window, and combines side/stimulus correction additively (not
% multiplicatively) to avoid over-correcting from a single noisy signal.
% Probabilities are clamped to [prob_floor, prob_ceil].

    persistent perf_ema
    if isempty(perf_ema)
        perf_ema = ones(1,4) * 0.5;   % start neutral at chance
    end

    lr         = 0.05;   % EMA learning rate (smaller = smoother/slower)
    alpha_side = 0.8;    % strength of side-bias correction [0,1]
    alpha_stim = 0.8;    % strength of stimulus-bias correction [0,1]
    prob_floor = 0.10;
    prob_ceil  = 0.40;
    min_valid_trials = 20;  % require some minimal history before correcting

    conditions = TrialRecord.ConditionsPlayed;
    errors     = TrialRecord.TrialErrors;

    valid_idx = find((errors == 0 | errors == 5) & conditions >= 1 & conditions <= 4);

    if isempty(valid_idx)
        prob = ones(1,4) / 4;
        idx_cond = find(rand <= cumsum(prob), 1, 'first');
        disp(['EMA prob (no data): ' num2str(prob(1),'%.2f') ', ' num2str(prob(2),'%.2f') ', ' ...
              num2str(prob(3),'%.2f') ', ' num2str(prob(4),'%.2f')])
        return
    end

    % Update EMA using only the most recent valid trial
    last_idx = valid_idx(end);
    last_cond = conditions(last_idx);
    last_outcome = (errors(last_idx) == 0);   % 1 if correct, 0 if wrong
    perf_ema(last_cond) = perf_ema(last_cond) + lr * (last_outcome - perf_ema(last_cond));

    if numel(valid_idx) < min_valid_trials
        prob = ones(1,4) / 4;
        idx_cond = find(rand <= cumsum(prob), 1, 'first');
        disp(['EMA prob (warming up): ' num2str(prob(1),'%.2f') ', ' num2str(prob(2),'%.2f') ', ' ...
              num2str(prob(3),'%.2f') ', ' num2str(prob(4),'%.2f')])
        return
    end

    perf = perf_ema;   % smoothed per-condition accuracy estimate

    % Marginal performance (1=A-left, 2=A-right, 3=B-left, 4=B-right)
    side_perf = [mean([perf(1), perf(3)]), ... % left
                 mean([perf(2), perf(4)])];    % right
    stim_perf = [mean([perf(1), perf(2)]), ... % A
                 mean([perf(3), perf(4)])];    % B

    side_need = 1 - side_perf;
    stim_need = 1 - stim_perf;

    side_factor = side_need / mean(side_need);
    stim_factor = stim_need / mean(stim_need);

    side_factor = 1 + alpha_side * (side_factor - 1);
    stim_factor = 1 + alpha_stim * (stim_factor - 1);

    % Additive blend (fix for multiplicative over-correction)
    w = zeros(1,4);
    w(1) = 1 + (stim_factor(1)-1) + (side_factor(1)-1);
    w(2) = 1 + (stim_factor(1)-1) + (side_factor(2)-1);
    w(3) = 1 + (stim_factor(2)-1) + (side_factor(1)-1);
    w(4) = 1 + (stim_factor(2)-1) + (side_factor(2)-1);
    w = max(w, 0.01);

    prob = w / sum(w);
    prob = apply_probability_floor(prob, prob_floor);
    prob = apply_probability_ceiling(prob, prob_ceil);

    disp(['EMA prob: ' num2str(prob(1),'%.2f') ', ' num2str(prob(2),'%.2f') ', ' ...
          num2str(prob(3),'%.2f') ', ' num2str(prob(4),'%.2f') ...
          ' | perf: ' num2str(perf(1),'%.2f') ', ' num2str(perf(2),'%.2f') ', ' ...
          num2str(perf(3),'%.2f') ', ' num2str(perf(4),'%.2f')])

    idx_cond = find(rand <= cumsum(prob), 1, 'first');
    if isempty(idx_cond)
        idx_cond = randi(4);
    end
end

function [idx_cond, prob] = pick_condition_blockwise_adaptive_bias( ...
    cond, TrialRecord, window_n)

% Blockwise adaptive bias-correcting sampler.
%
% Probabilities are recalculated only after every window_n valid trials.
% Between updates, the previously calculated probabilities are reused.
%
% Valid outcomes:
%   TrialError 0 = correct
%   TrialError 5 = incorrect choice

    conditions = TrialRecord.ConditionsPlayed;
    errors = TrialRecord.TrialErrors;

    alpha_side = 0.8;
    alpha_stim = 0.8;
    alpha_ind  = 0.4;
    prob_floor = 0.10;

    % Valid trials used for performance estimation
    valid_idx = find( ...
        (errors == 0 | errors == 5) & ...
        conditions >= 1 & conditions <= 4);

    n_valid = numel(valid_idx);

    % Before the first complete window, use equal probabilities
    if n_valid < window_n
        prob = ones(1,4) / 4;

        disp(['Using initial probabilities: ' ...
            num2str(prob(1),'%.2f') ', ' ...
            num2str(prob(2),'%.2f') ', ' ...
            num2str(prob(3),'%.2f') ', ' ...
            num2str(prob(4),'%.2f')]);

    % Update only at 40, 80, 120, ... valid trials
    elseif mod(n_valid, window_n) == 0

        % Use only the most recent complete window
        recent_idx = valid_idx(end-window_n+1:end);

        cond_hist = conditions(recent_idx);
        err_hist  = errors(recent_idx);

        perf = zeros(1,4);

        for c = 1:4
            n_correct = sum(cond_hist == c & err_hist == 0);
            n_wrong   = sum(cond_hist == c & err_hist == 5);

            % Laplace-smoothed performance
            perf(c) = (n_correct + 1) / ...
                      (n_correct + n_wrong + 2);
        end

        side_perf = [
            mean([perf(1), perf(3)]), ...
            mean([perf(2), perf(4)])
        ];

        stim_perf = [
            mean([perf(1), perf(2)]), ...
            mean([perf(3), perf(4)])
        ];

        side_need = 1 - side_perf;
        stim_need = 1 - stim_perf;
        ind_need  = 1 - perf;

        side_factor = side_need / mean(side_need);
        stim_factor = stim_need / mean(stim_need);
        ind_factor  = ind_need  / mean(ind_need);

        side_factor = 1 + alpha_side * (side_factor - 1);
        stim_factor = 1 + alpha_stim * (stim_factor - 1);
        ind_factor  = 1 + alpha_ind  * (ind_factor  - 1);

        % w = zeros(1,4);
        % 
        % w(1) = stim_factor(1) * side_factor(1) * ind_factor(1);
        % w(2) = stim_factor(1) * side_factor(2) * ind_factor(2);
        % w(3) = stim_factor(2) * side_factor(1) * ind_factor(3);
        % w(4) = stim_factor(2) * side_factor(2) * ind_factor(4);

        w = zeros(1,4);
        w(1) = 1 + alpha_stim*(stim_factor(1)-1) + alpha_side*(side_factor(1)-1);
        w(2) = 1 + alpha_stim*(stim_factor(1)-1) + alpha_side*(side_factor(2)-1);
        w(3) = 1 + alpha_stim*(stim_factor(2)-1) + alpha_side*(side_factor(1)-1);
        w(4) = 1 + alpha_stim*(stim_factor(2)-1) + alpha_side*(side_factor(2)-1);
        % keep weights positive
        w = max(w, 0.01);

        if any(~isfinite(w)) || all(w <= 0)
            w = ones(1,4);
        end

        prob = w / sum(w);
        prob = apply_probability_floor(prob, prob_floor);
        prob = apply_probability_ceiling(prob, prob_ceil);

        % disp(['Updated probabilities after ' ...
        %     num2str(n_valid) ' valid trials: ' ...
        %     num2str(prob(1),'%.2f') ', ' ...
        %     num2str(prob(2),'%.2f') ', ' ...
        %     num2str(prob(3),'%.2f') ', ' ...
        %     num2str(prob(4),'%.2f')]);
        disp(['Update prob: ' num2str(prob(1),'%.2f') ', ' num2str(prob(2),'%.2f') ', ' ...
                  num2str(prob(3),'%.2f') ', ' num2str(prob(4),'%.2f')])

    else
        % Between update points, reuse the previous probabilities
        if isfield(TrialRecord.User, 'bias_prob') && ...
                numel(TrialRecord.User.bias_prob) == 4

            prob = TrialRecord.User.bias_prob;
            disp(['Update prob: ' num2str(prob(1),'%.2f') ', ' num2str(prob(2),'%.2f') ', ' ...
                  num2str(prob(3),'%.2f') ', ' num2str(prob(4),'%.2f')])
        else
            % Safety fallback
            prob = ones(1,4) / 4;
            disp(['Update prob: ' num2str(prob(1),'%.2f') ', ' num2str(prob(2),'%.2f') ', ' ...
                  num2str(prob(3),'%.2f') ', ' num2str(prob(4),'%.2f')])
        end
    end

    % Sample the next condition using the current probabilities
    idx_cond = find(rand <= cumsum(prob), 1, 'first');

    if isempty(idx_cond)
        idx_cond = randi(4);
    end
end


function prob = apply_probability_floor(prob, floor_val)
% Enforces a minimum probability for each entry and renormalizes.

    n = numel(prob);

    % If floor is impossible, fall back to uniform
    if floor_val * n >= 1
        prob = ones(1,n) / n;
        return
    end

    prob = prob(:)' / sum(prob);

    low = prob < floor_val;
    if ~any(low)
        return
    end

    deficit = sum(floor_val - prob(low));
    prob(low) = floor_val;

    high = ~low;
    high_sum = sum(prob(high));

    if high_sum <= 0
        prob = ones(1,n) / n;
        return
    end

    prob(high) = prob(high) - deficit * (prob(high) / high_sum);

    % Numerical safety
    prob(prob < 0) = 0;
    prob = prob / sum(prob);
end

function prob = apply_probability_ceiling(prob, ceil_val)
% Enforces a maximum probability for each entry and renormalizes,
% redistributing the excess to the entries below the ceiling.

    n = numel(prob);

    % If ceiling is impossible (e.g. too low to sum to 1), fall back to uniform
    if ceil_val * n <= 1
        prob = ones(1,n) / n;
        return
    end

    prob = prob(:)' / sum(prob);

    high = prob > ceil_val;
    if ~any(high)
        return
    end

    excess = sum(prob(high) - ceil_val);
    prob(high) = ceil_val;

    low = ~high;
    low_sum = sum(prob(low));

    if low_sum <= 0
        prob = ones(1,n) / n;
        return
    end

    prob(low) = prob(low) + excess * (prob(low) / low_sum);

    % Numerical safety
    prob(prob < 0) = 0;
    prob = prob / sum(prob);
end


function out_files = make_progressive_images(full_img_path, empty_img_path, n_levels, out_prefix)
% Make n_levels images going from empty to full image.
% Files are overwritten every session.

    img_full  = im2double(imread(full_img_path));
    img_empty = im2double(imread(empty_img_path));

    % Match size if needed
    if size(img_empty,1) ~= size(img_full,1) || size(img_empty,2) ~= size(img_full,2)
        img_empty = imresize(img_empty, [size(img_full,1), size(img_full,2)]);
    end

    % Match channels if needed
    if size(img_empty,3) ~= size(img_full,3)
        if size(img_empty,3) == 1 && size(img_full,3) == 3
            img_empty = repmat(img_empty, [1 1 3]);
        elseif size(img_full,3) == 1 && size(img_empty,3) == 3
            img_full = repmat(img_full, [1 1 3]);
        end
    end

    out_files = cell(1,n_levels);

    for k = 1:n_levels
        alpha = (k-1) / (n_levels-1);   % 0 = empty, 1 = full
        img_k = (1-alpha) * img_empty + alpha * img_full;

        out_files{k} = sprintf('%s_%03d.png', out_prefix, k);
        imwrite(img_k, out_files{k});   % overwrite old file
    end
end

% =====================================================================
% dms5 helper functions
% =====================================================================
function info = detect_stim_levels(d)
% Finds the stimulus type (LEI/MEI or cir/rad) and the number of levels in folder d.
% Levels must be <A>_0 ... <A>_K and <B>_0 ... <B>_K (<A>_K = <B>_K = middle).
    if ~isfolder(d), error('dms5: stimulus folder not found: %s', d); end
    if isfile(fullfile(d, 'LEI_0.png')) && isfile(fullfile(d, 'MEI_0.png'))
        A = 'LEI'; B = 'MEI'; xLabel = 'Morph level'; yLabel = 'P(report MEI)';
    elseif isfile(fullfile(d, 'cir_0.png')) && isfile(fullfile(d, 'rad_0.png'))
        A = 'cir'; B = 'rad'; xLabel = 'Noise level (circular to radial)'; yLabel = 'P(report radial)';
    else
        error('dms5: %s must contain LEI_0.png + MEI_0.png or cir_0.png + rad_0.png.', d);
    end
    k = 0;
    while isfile(fullfile(d, sprintf('%s_%d.png', A, k))) && isfile(fullfile(d, sprintf('%s_%d.png', B, k)))
        k = k + 1;
    end
    if k < 2, error('dms5: %s needs at least %s_0/%s_0 and %s_1/%s_1.', d, A, B, A, B); end
    num_morph = k;
    n_points  = 2*num_morph - 1;

    % x positions for the userplot: morph_levels.mat (t) or noise_levels.mat (p), else evenly spaced
    x = [];
    try
        if isfile(fullfile(d, 'morph_levels.mat'))
            S = load(fullfile(d, 'morph_levels.mat'));
            if isfield(S, 't') && numel(S.t) == n_points, x = S.t(:)'; end
        end
        if isempty(x) && isfile(fullfile(d, 'noise_levels.mat'))
            S = load(fullfile(d, 'noise_levels.mat'));
            if isfield(S, 'p') && numel(S.p) == num_morph
                p = S.p(:)';
                x = [p(1:end-1)-1, 0, 1-fliplr(p(1:end-1))];
                xLabel = 'Signed signal fraction';
            end
        end
    catch
        x = [];
    end
    if isempty(x), x = linspace(0, 1, n_points); end

    labels = cell(1, n_points);
    for j = 0:num_morph-2
        labels{j+1}        = sprintf('%s_%d', A, j);
        labels{n_points-j} = sprintf('%s_%d', B, j);
    end
    labels{num_morph} = 'mid';

    info = struct('dir', d, 'A', A, 'B', B, 'num_morph', num_morph, 'x', x, ...
        'labels', {labels}, 'xLabel', xLabel, 'yLabel', yLabel);
    fprintf('dms5 stimuli: %s/%s, %d levels per side (%s_0 ... mid ... %s_0) in %s\n', ...
        A, B, num_morph, A, B, d);
end

function T = make_ms_table(base, offset, stim_type)
% Copy of the morph-level table with condition numbers offset+c and column 14 = stimulation type.
    T = base;
    for i = 1:size(T, 1)
        T{i, 1} = offset + base{i, 1};
    end
    T(:, 14) = {stim_type};
end

function [row, st] = pick_microstim_condition(tab, st, presentation, TrialRecord, mode, freq)
% Picks the next microstimulation trial. st: pool (rows left in this round),
% pending (row being run; kept until the trial ends with 0 or 5), round, completed, n.
    n = size(tab, 1);
    last_err  = TrialRecord.TrialErrors(end);
    last_cond = TrialRecord.ConditionsPlayed(end);

    % 1) the pending condition was completed (correct or wrong choice) -> remove it from the round
    if ~isempty(st.pending) && last_cond == tab{st.pending, 1} && ismember(last_err, [0 5])
        st.completed = st.completed + 1;
        st.pool(find(st.pool == st.pending, 1)) = [];
        st.pending = [];
        round_done = isempty(st.pool);
        if ~strcmp(presentation, 'RandomWithoutReplacement')
            round_done = mod(st.completed, n) == 0;      % Random / ManualFrequency: every n trials
        end
        if round_done
            fprintf('======== microstim %s: ROUND %d COMPLETE (%d trials) ========\n', mode, st.round, n);
            st.round = st.round + 1;
            st.pool  = randperm(n);
        end
    end

    % 2) choose a new condition (an error trial keeps the pending one -> repeated)
    if isempty(st.pending)
        switch presentation
            case 'RandomWithoutReplacement'
                st.pending = st.pool(1);
            case 'Random'
                st.pending = randi(n);
            case 'ManualFrequency'
                base = mod(cell2mat(tab(:, 1)) - 1, 100) + 1;     % morph-level condition of each row
                f = ones(1, max(base));
                nf = min(numel(freq), numel(f));
                f(1:nf) = freq(1:nf);
                w = f(base);  w(w < 0) = 0;
                if sum(w) == 0, error('microstim ManualFrequency: all frequencies are zero'); end
                st.pending = find(rand <= cumsum(w) / sum(w), 1, 'first');
                if isempty(st.pending), st.pending = find(w > 0, 1, 'last'); end
            otherwise
                error(['microstim_presentation must be ''RandomWithoutReplacement'', ''Random'' ' ...
                       'or ''ManualFrequency'' (now ''%s'').'], presentation);
        end
    end
    row = tab(st.pending, :);
    names = {'control', 'monopolar', 'bipolar'};
    fprintf('microstim %s | round %d | %d/%d done | cond %d (%s)\n', mode, st.round, ...
        st.completed - (st.round - 1)*n, n, row{1}, names{row{14} + 1});
end

function ti = make_trial_info(row, info, mode, round_nr)
% What the trial is: experiment, stimulation type, level, category, side.
    num = row{1};
    ti = struct();
    ti.experiment = 'training';
    ti.microstim_mode = 'None';
    ti.microstim_round = 0;
    if num > 100
        ti.experiment = 'microstim';
        ti.microstim_mode = mode;
        ti.microstim_round = round_nr;
    end
    ti.stim_type = 0;
    if size(row, 2) >= 14 && ~isempty(row{14}), ti.stim_type = row{14}; end
    names = {'control', 'monopolar', 'bipolar'};
    ti.stim_type_name = names{ti.stim_type + 1};
    base = mod(num - 1, 100) + 1;                 % morph-level condition 1..4*num_morph
    ti.base_condition = base;
    k = floor((base - 1) / 4);
    ti.level_index = k;                           % 0 = LEI_0/cir_0 ... num_morph-1 = mid
    if mod(base - 1, 4) < 2, ti.sample_category = info.A; else, ti.sample_category = info.B; end
    if k == info.num_morph - 1
        ti.level_name = 'mid';
    else
        ti.level_name = sprintf('%s_%d', ti.sample_category, k);
    end
    if mod(base, 2) == 1, ti.target_side = 'left'; else, ti.target_side = 'right'; end
    ti.stim_dir = info.dir;
end
