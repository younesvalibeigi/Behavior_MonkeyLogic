hotkey('q', 'escape_screen(); assignin(''caller'',''continue_'',false);');
bhv_code(10,'Fix Cue',20,'Sample_control',21,'Sample_monopolar',22,'Sample_bipolar',...
    30,'Delay',40,'Go',50,'Reward');  % behavioral codes

mouse_.showcursor(false);          % hide the mouse cursor from the subject; true, by default


fix_eventmaker = 10;
%sample_eventmaker = 20-control, 21-microstim1, 22-microstim2 
delay_eventmaker = 30;
go_eventmaker = 40;
reward_eventmaker = 50;

% detect an available tracker
if exist('eye_','var'), tracker = eye_;
elseif exist('eye2_','var'), tracker = eye2_;
elseif exist('joy_','var'), tracker = joy_; showcursor(true);
elseif exist('joy2_','var'), tracker = joy2_; showcursor2(true);
else, error('This demo requires eye or joystick input. Please set it up or turn on the simulation mode.');
end

% define time intervals (in ms):
familiarization_time = 10000; % 10000
wait_for_fix = 20000; %5000;
initial_fix = 500;
sample_time = 1000;
delay_range_ms = [250, 500]; % original, but it could be defferent through editable
delay = randi([delay_range_ms(1), delay_range_ms(2)]); %700; % random 200-500 ms --> saccade delay (monkey should  not predict time), super saccade
prechoice_fix_time = 50;  % ms
max_reaction_time = 3000;
hold_target_time = 50; %500; % for arya is 800

% If previous trial was early saccade, reuse previous trial's delay_time
% This is added becuase the monkey learns to do early saccade until get a
% trial with short delay period
if ~isempty(TrialRecord.TrialErrors) && ismember(TrialRecord.TrialErrors(end), [4 8])
   delay = TrialRecord.User.delay_previous;
   disp('Early saccade detected')
end
% Store current delay for the next trial
TrialRecord.User.delay_previous = delay;

% fixation window (in degrees):
fix_radius = 1.9;
hold_radius = 2.5;
choice_radius = 3;

saccade_rotation_deg = 0;
% Amplitude (in degrees) for random rotation of the target/distractor pair
% around the fixation point each trial. Each trial randomly uses
% -saccade_rotation_deg, 0, or +saccade_rotation_deg. Set to 0 to disable.

reward_duration = 180;
reward_interval = 100;
reward_schedule_type = 'Probabilistic'; %'Probabilistic' 'ConsecutiveCorrect', 'SideSwitchBonus'

numbers_drops = [0, 1, 2, 3, 4];
probabilities_drops = [0.00, 0.10, 0.00, 0.00 0.00];
reward_dur_afterDelay = 0; % if 0, no reward after delay, if 


wrongChoice_delay = 1000; %1100;
fixBreak_delay = 500;
earlySaccade_delay = 1500; % Early saccade (Train monkey to think instead of randomly choosing)

% retrive frequencies
freq_morph0 = [1 1 1 1]; % [LEI_0-left LEI_0-right MEI_0-left MEI_0-right] (conditions 1-4)
freq_morph1 = [1 1 1 1]; % First morph levels
freq_morph2 = [1 1 1 1]; % Second morph levels
freq_morph3 = [1 1 1 1]; % third morph levels
freq_morph4 = [1 1 1 1]; % Last morph levels

single_vs_double_choice = 'Single'; % 'Double' % This line is for training phase
% In signle, only one choice is shown to the monkey, so monkey only need to
% saccade, in Double, two choices is given to the monkey

bias_correction = 'None';
% None: Randomly choose a condition
% AdaptiveBiasCorrection: correct for side and stimulus bias (side:
% leftvsright), stimulus(A vs B)
% 'ProgressiveDistractorContrast': increase the contrast of the distarctor
% over 100 steps everytime the monkey get that condition right

% This is for CategoryBlockSwitch Algorithm
category_block_size = 50; % number of valid (correct/wrong) trials before switching category
category_start = 1; % which category to start with: 1 = conditions [1 2], 2 = conditions [3 4]

manual_contrast_level = 50; % 1-100, distractor contrast % for 'ManualContrast' bias_correction mode

morph_presentation = 'None';
% 'None': morph levels are not used; bias_correction chooses the algorithm (as in dms3)
% 'Random': randomly pick one morph-level condition every trial
% 'RandomWithoutReplacement': show every morph-level condition once, then refill
% 'ManualFrequency': pick morph conditions using freq_morph0..freq_morph4

% ---- dms5: microstimulation experiment ----
microstim_mode = 'None';
% 'None'                : no microstimulation; the options above choose the trials (training)
% 'Monopolar'           : each round = every morph-level condition once as control + once with monopolar stimulation (TTL 1)
% 'Bipolar'             : each round = every condition once as control + once with bipolar stimulation (TTL 2)
% 'MonopolarAndBipolar' : each round = every condition twice as control + once monopolar + once bipolar
% Half of the trials of a round are always control. Any value other than 'None'
% OVERRIDES single_vs_double_choice, bias_correction and morph_presentation.
microstim_presentation = 'RandomWithoutReplacement';
% 'RandomWithoutReplacement': every condition of the round once, in random order, then the next round
% 'Random'                  : a random condition every trial (a round = that many completed trials)
% 'ManualFrequency'         : weights from freq_morph0..freq_morph4 (same weight for control / monopolar / bipolar)
delay_microstim_monopolar = 0;   % ms from sample onset to the TTL 1 pulse
delay_microstim_bipolar   = 0;   % ms from sample onset to the TTL 2 pulse

editable('fix_radius', 'hold_radius', 'choice_radius', 'saccade_rotation_deg', ...
    'familiarization_time', 'sample_time', 'delay_range_ms', 'prechoice_fix_time', 'hold_target_time', ...
    'reward_duration', 'reward_interval', 'reward_schedule_type', 'probabilities_drops', 'reward_dur_afterDelay', ...
    'wrongChoice_delay', 'fixBreak_delay', 'earlySaccade_delay', ...
    'freq_morph0', 'freq_morph1', 'freq_morph2', 'freq_morph3', 'freq_morph4', ...
    'single_vs_double_choice', ...
    'bias_correction', 'category_block_size', 'category_start', 'manual_contrast_level', ...
    'morph_presentation', 'microstim_mode', 'microstim_presentation');
bhv_variable('fix_radius', fix_radius, ...
    'hold_radius', hold_radius, ...
    'choice_radius', choice_radius, ...
    'saccade_rotation_deg', saccade_rotation_deg, ...
    'familiarization_time', familiarization_time, ... ,
    'sample_time', sample_time, ...
    'delay_time', delay, ...
    'delay_range_ms', delay_range_ms, ...
    'prechoice_fix_time', prechoice_fix_time, ...
    'hold_target_time', hold_target_time, ...
    'reward_duration', reward_duration, ...
    'reward_interval', reward_interval, ...
    'reward_schedule_type', reward_schedule_type, ...
    'probabilities_drops', probabilities_drops, ...
    'wrongChoice_delay', wrongChoice_delay, ...
    'fixBreak_delay', fixBreak_delay, ...
    'earlySaccade_delay', earlySaccade_delay, ...
    'bias_correction', bias_correction, ...
    'category_block_size', category_block_size, ...
    'category_start', category_start, ...
    'manual_contrast_level', manual_contrast_level, ...
    'morph_presentation', morph_presentation, ...
    'microstim_mode', microstim_mode, ...
    'microstim_presentation', microstim_presentation, ...
    'delay_microstim_monopolar', delay_microstim_monopolar, ...
    'delay_microstim_bipolar', delay_microstim_bipolar);


% This example does not use TaskObjects and creates stimuli with adapters.
cond = TrialRecord.User.cond;
% Conditions = {1:cond_num, 2:frequency, 3:block_num, 4:fix, 5:sample, 6:sample_pos,
    % 7:sample_size, 8:target, 9:target_pos, 10:target_size, 11:distractor, 12:distractor_pos, 13:distractor_size}

% Randomly rotate target/distractor pair around fixation to break motor bias
if ~TrialRecord.User.initalCond && saccade_rotation_deg > 0
    rot_choices = [-saccade_rotation_deg, 0, saccade_rotation_deg];
    theta = rot_choices(randi(3));
    %theta_rad = deg2rad(theta);
    fix_pt = cond{4};
    % disp(['saccade_rotation_deg=' num2str(saccade_rotation_deg,'%.6f') ...
    %       ' theta=' num2str(theta,'%.6f') ...
    %       ' fix_pt=' mat2str(fix_pt) ...
    %       ' target_pre=' mat2str(cond{9}) ...
    %       ' distractor_pre=' mat2str(cond{12})]);
    cond{9}  = rotate_position_around_point(cond{9},  fix_pt, theta);
    cond{12} = rotate_position_around_point(cond{12}, fix_pt, theta);
    TrialRecord.User.saccade_rotation_used = theta;
    % disp(['target_post=' mat2str(cond{9}) ' distractor_post=' mat2str(cond{12})]);
end

% ---- Save stimulus info for this trial (stored per trial in UserVars) ----
[~, stim_sample_name, stim_sample_ext] = fileparts(cond{5});
[~, stim_target_name, stim_target_ext] = fileparts(cond{8});
[~, stim_distr_name,  stim_distr_ext]  = fileparts(cond{11});
bhv_variable('cond_number',     cond{1}, ...
    'sample_file',      cond{5}, ...                              % full path
    'sample_name',      [stim_sample_name stim_sample_ext], ...   % e.g. LEI_2.png
    'sample_pos',       cond{6}, ...
    'sample_size',      cond{7}, ...
    'target_file',      cond{8}, ...
    'target_name',      [stim_target_name stim_target_ext], ...
    'target_pos',       cond{9}, ...                              % after rotation
    'distractor_file',  cond{11}, ...
    'distractor_name',  [stim_distr_name stim_distr_ext], ...
    'distractor_pos',   cond{12});                                % after rotation

% ---- dms5: what this trial is (set by dms5_userloop) ----
if isfield(TrialRecord.User, 'trial_info') && ~isempty(TrialRecord.User.trial_info)
    ti = TrialRecord.User.trial_info;
    bhv_variable('experiment',      ti.experiment, ...        % 'training' or 'microstim'
        'stim_type',                ti.stim_type, ...         % 0 control, 1 monopolar, 2 bipolar
        'stim_type_name',           ti.stim_type_name, ...
        'microstim_round',          ti.microstim_round, ...   % 0 for training trials
        'base_condition',           ti.base_condition, ...    % morph-level condition 1..4*num_morph
        'level_index',              ti.level_index, ...       % 0 = LEI_0/cir_0 ... num_morph-1 = mid
        'level_name',               ti.level_name, ...        % e.g. 'LEI_2', 'cir_1', 'mid'
        'sample_category',          ti.sample_category, ...   % 'LEI'/'MEI' or 'cir'/'rad'
        'target_side',              ti.target_side, ...
        'stim_dir',                 ti.stim_dir);
end

if strcmp(MLConfig.FixationPointShape,'Square')
    fixation_point = BoxGraphic(null_);
    fix_size = MLConfig.FixationPointDeg;
else
    fixation_point = CircleGraphic(null_);
    fix_size = MLConfig.FixationPointDeg * 2;  % radius to diameter
end
fix_color = MLConfig.FixationPointColor;
fixation_point.List = { fix_color, fix_color, fix_size, cond{4} };  % { edge_color, face_color, size, position }
sample = ImageGraphic(null_);
sample.List = { cond{5}, cond{6}, cond{7} };  % sample: { image_file, position, size }
targets_distractor = ImageGraphic(null_);
targets_distractor.List = { cond{8}, cond{9}, cond{10};  % The 1st image is the target.
    cond{11}, cond{12}, cond{13} };             % The 2nd one is the distractor.




% familiarization: show BOTH choice images for familiarization_time (same positions)
learn_targets = ImageGraphic(null_);
learn_targets.List = { cond{8}, [-6 0], cond{10};  % The 1st image is the target.
    cond{11}, [6 0], cond{13} };             % The 2nd one is the distractor.

% scene 0: familiarization (time only)
tc0 = TimeCounter(null_);
tc0.Duration = familiarization_time;
con0 = Concurrent(tc0);
con0.add(learn_targets);
scene0 = create_scene(con0);


% scene 1: fixation
fix1 = SingleTarget(tracker);
fix1.Target = fixation_point;  % fixation_point will be turned on and off by SingleTarget
fix1.Threshold = fix_radius;
wth1 = WaitThenHold(fix1);
wth1.WaitTime = wait_for_fix;
wth1.HoldTime = initial_fix;
scene1 = create_scene(wth1);

% scene 2: sample
% Generating ttl signal (dms5): the stimulation type comes from the condition
% (column 14: 0 = control, 1 = monopolar, 2 = bipolar). Training conditions
% have no column 14 and are control. TTL 3 marks the sample onset in every trial.
stim_type = 0;
if numel(cond) >= 14 && ~isempty(cond{14}), stim_type = cond{14}; end
if stim_type == 0                 % control: sample marker only
    ttl = TTLOutput(tracker);
    ttl.Port = 3;
    ttl.Duration = 10;
    sample_eventmaker = 20;
else
    if stim_type == 1             % monopolar (single site): TTL 1
        ttl_port = 1;
        ttl_delay = delay_microstim_monopolar;
        sample_eventmaker = 21;
    else                          % bipolar: TTL 2
        ttl_port = 2;
        ttl_delay = delay_microstim_bipolar;
        sample_eventmaker = 22;
    end
    % add the ttl 3 signal with the microstim signal
    ttl = TTLOutput(tracker);
    ttl.Port = [ttl_port 3];
    ttl.Duration = [10 10];
    ttl.Delay = [ttl_delay 0];
end
fix2 = SingleTarget(ttl);
fix2.Target = fixation_point;
fix2.Threshold = fix_radius;
wth2 = WaitThenHold(fix2);
wth2.WaitTime = 0;
wth2.HoldTime = sample_time;
con2 = Concurrent(wth2);
con2.add(sample);
scene2 = create_scene(con2);

% scene 3: delay
fix3 = SingleTarget(tracker);
fix3.Target = fixation_point;
fix3.Threshold = hold_radius;
wth3 = WaitThenHold(fix3);
wth3.WaitTime = 0;
wth3.HoldTime = delay;
scene3 = create_scene(wth3);

% scene 4: choices (target and distractor) appear, but fixation is still required
fix4 = SingleTarget(tracker);
fix4.Target = fixation_point;
fix4.Threshold = hold_radius;   % or fix_radius if you want stricter fixation
wth4 = WaitThenHold(fix4);
wth4.WaitTime = 0;
wth4.HoldTime = prechoice_fix_time;
con4 = Concurrent(wth4);
con4.add(targets_distractor);   % show target and distractor while fixation remains required
scene4 = create_scene(con4);

% scene 5: choice
mul5 = MultiTarget(tracker);
mul5.Target = targets_distractor;
mul5.Threshold = choice_radius;%fix_radius;
mul5.WaitTime = max_reaction_time;
mul5.HoldTime = hold_target_time;
mul5.TurnOffUnchosen = false; %true;        % Determine whether to turn off the unchosen targets when one of the targets is chosen. true: turn off, false: keep the image
scene5 = create_scene(mul5);

% Familiarization ONCE per run (robust)
fam_done = TrialRecord.User.initalCond;

if TrialRecord.User.initalCond
    fprintf('Familiarization --------\n');
    run_scene(scene0, 5);
    fam_done = true;
    error_type = 9;
else
    %fprintf('Trial %d | Condition %d --------\n', TrialRecord.CurrentTrialNumber, cond{1});


    % DMS TASK:
    % errors: 
    % 0: complete and choosing target
    % 1: no fixation
    % 2: fixation aquired but not held (no sample shown)
    % 3: not maintaining fixation on the sample
    % 4: break fixation during the delay
    % 5: choosing the distractor
    % 6: choosing neither the distractor nor the target
    % 7: breaking the fixation on target or distractor
    % 8: early saccade / fixation break before go cue while choices are
    % presented
    error_type = 0;
    
    run_scene(scene1,fix_eventmaker); % Run the first scene (eventmaker 10)
    if ~wth1.Success      % If the WithThenHold failed (either fixation is not acquired or broken during hold), check whether we were waiting for fixation.
        if wth1.Waiting
            error_type = 1;%4; % If so, fixation was never made and therefore this is a "no fixation (1)" error.
        else
            error_type = 2;%3;    % If we were not waiting, it means that fixation was acquired but not held,
        end
    end
    
    if 0==error_type
        run_scene(scene2,sample_eventmaker);   % Run the second scene (eventmarker Control:20, microstim1:21, microstim2:22, microstim3:23)
        if ~wth2.Success   % The failure of WithThenHold indicates that the subject didn't maintain fixation on the sample image.
            error_type = 3;    % So it is a "break fixation (3)" error.
        end
    end
    
    if 0==error_type
        run_scene(scene3,delay_eventmaker);    % Run the third (delay) scene (eventmarker 30)
        if ~wth3.Success
            error_type = 4;%3; % break fixation (4)
        end
    end

    % Scene 4: choices visible, but monkey must keep fixation
    if prechoice_fix_time > 0
        if 0==error_type
            run_scene(scene4,go_eventmaker);
            if ~wth4.Success
                error_type = 8;   % early saccade / fixation break before go cue
            end
        end
    end
    
    if 0==error_type
        if reward_dur_afterDelay > 0 %strcmp(reward_afterDelay, 'True')
            goodmonkey(reward_dur_afterDelay, 'juiceline',1, 'numreward',1, 'pausetime',reward_interval, 'eventmarker',reward_eventmaker, 'nonblocking', 2);
        end
        t_target = run_scene(scene5,go_eventmaker); % Run the fourth scene (eventmarker 40)
        if mul5.Success
            rt = mul5.RT;                % Assign rt for the reaction time graph. The same as rt = mul5.AcquiredTime - t_target;
            if 1~=mul5.ChosenTarget  % Image 1 is target; Image 2 is distractor.
                error_type = 5;      % One of the images was selected, but it was an incorrect choice.
            end
        else                       % The failure of MultiTarget means that none of the targets was chosen.
            if mul5.Waiting         % If we were waiting for the target selection (in other words, the gaze did not 
                error_type = 6;%2;     % land on either the target or distractor), it is a "late response (6)" error.
            else
                error_type = 7;%3;   % Otherwise, the fixation is broken (7) and the choice was not held to the end.
            end
        end
    end
    
    % reward
    if 0==error_type
        idle(0);
        %goodmonkey(reward_duration, 'juiceline',1, 'numreward',1, 'pausetime',200, 'eventmarker',reward_eventmaker);
        % give juice with random number of drops.
        % Define the numbers and their corresponding probabilities
        %numbers = [0, 1, 2, 3, 4];
        %probabilities = [0.05, 0.75, 0.15, 0.04 0.01];
        % Sample a number based on the specified probabilities
        % Sample a number based on the specified probabilities_drops
        if strcmp(reward_schedule_type, 'Probabilistic')
            num_juice = randsample(numbers_drops, 1, true, probabilities_drops);
            goodmonkey(reward_duration, 'juiceline',1, 'numreward',num_juice, 'pausetime',reward_interval, 'eventmarker',reward_eventmaker, 'nonblocking', 2);
        elseif strcmp(reward_schedule_type, 'ConsecutiveCorrect')
            errors = TrialRecord.TrialErrors;

            % include the current trial as correct, because error_type is 0 here
            recent_errors = [TrialRecord.TrialErrors 0];
            consecutive_correct = find(recent_errors ~= 0, 1, 'last');
            consecutive_correct = length(recent_errors) - max(consecutive_correct, 0);
        
            if consecutive_correct >= 4
                num_juice = 3;
            elseif consecutive_correct >= 3
                num_juice = 2;
            else
                num_juice = 1;
            end
            goodmonkey(reward_duration, 'juiceline',1, 'numreward',num_juice, 'pausetime',reward_interval, 'eventmarker',reward_eventmaker, 'nonblocking', 2);

        elseif strcmp(reward_schedule_type, 'SideSwitchBonus')
            errors = TrialRecord.TrialErrors;
            conditions = TrialRecord.ConditionsPlayed;
        
            % Default: one drop for every correct trial
            num_juice = 1;
        
            if numel(errors) >= 2
        
                % Previous two base conditions
                prev2_cond = mod(conditions(end-1:end) - 1, 4) + 1;
        
                % Current base condition
                curr_cond = mod(cond{1} - 1, 4) + 1;
        
                % Convert to side: left = 1, right = 2
                prev2_side = 2 * ones(size(prev2_cond));
                prev2_side(prev2_cond == 1 | prev2_cond == 3) = 1;
        
                curr_side = 2;
                if curr_cond == 1 || curr_cond == 3
                    curr_side = 1;
                end
        
                % Bonus if previous 2 trials were correct, same side,
                % and current correct trial is opposite side
                if all(errors(end-1:end) == 0) && ...
                        prev2_side(1) == prev2_side(2) && ...
                        curr_side ~= prev2_side(1)
        
                    num_juice = 3;
                end
            end
            
            goodmonkey(reward_duration, 'juiceline',1, 'numreward',num_juice, 'pausetime',reward_interval, 'eventmarker',reward_eventmaker, 'nonblocking', 2);
        
        end

                                                                                
    elseif 5 == error_type % choosing the distractor    || 6 == error_type || 7 == error_type 
        idle(wrongChoice_delay);  %100 %Previously 1100              % Clear screens
    elseif 3 == error_type % Break fixation during sample  
        idle(fixBreak_delay) %20 % 2000 previously
    elseif 4 == error_type || 8 == error_type % Jump to saccade before target show up (Train the monkey to be patient)
        idle(earlySaccade_delay) 
    else
        idle(0)
    end
end
trialerror(error_type);

% the function to rotate the distractor and target relative to the
% fixation point
function pos_out = rotate_position_around_point(pos, center, theta_deg)
    theta_rad = deg2rad(theta_deg); % It cause double conversion
    dx = pos(1) - center(1);
    dy = pos(2) - center(2);
    pos_out = [center(1) + dx*cos(theta_rad) - dy*sin(theta_rad), ...
               center(2) + dx*sin(theta_rad) + dy*cos(theta_rad)];
end