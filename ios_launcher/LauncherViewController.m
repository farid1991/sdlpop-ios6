// ios_launcher/LauncherViewController.m
// 100% iOS 6.0 SDK compatible UIKit Launcher (no iOS 7+ APIs used).

#import "LauncherViewController.h"
#import "LauncherAppDelegate.h"
#import "SDLPoPBridge.h"

typedef NS_ENUM(NSInteger, LauncherSection) {
    LauncherSectionMod = 0,
    LauncherSectionDisplay,
    LauncherSectionParameters,
    LauncherSectionCommandPreview,
    LauncherSectionCount
};

static NSString *const kPrefSelectedMod       = @"sdlpop_selected_mod";
static NSString *const kPrefHwAccel           = @"sdlpop_hw_accel";
static NSString *const kPrefAspectRatio       = @"sdlpop_aspect_ratio";
static NSString *const kPrefIntegerScaling    = @"sdlpop_integer_scaling";
static NSString *const kPrefScalingType       = @"sdlpop_scaling_type";
static NSString *const kPrefEnableSound       = @"sdlpop_enable_sound";
static NSString *const kPrefEnableMusic       = @"sdlpop_enable_music";
static NSString *const kPrefEnableReplay      = @"sdlpop_enable_replay";
static NSString *const kPrefControlMode       = @"sdlpop_control_mode";
static NSString *const kPrefMegahit           = @"sdlpop_flag_megahit";
static NSString *const kPrefStartLevelEnabled = @"sdlpop_flag_start_level_on";
static NSString *const kPrefStartLevel        = @"sdlpop_flag_start_level";
static NSString *const kPrefMute              = @"sdlpop_flag_mute";
static NSString *const kPrefPlayDemo          = @"sdlpop_flag_playdemo";
static NSString *const kPrefDraw              = @"sdlpop_flag_draw";
static NSString *const kPrefRecord            = @"sdlpop_flag_record";
static NSString *const kPrefExtraArgs         = @"sdlpop_extra_args";

@interface LauncherViewController ()

@property (nonatomic, strong) NSMutableArray *availableMods;
@property (nonatomic, copy) NSString *selectedModFolder;

// Display Settings
@property (nonatomic, assign) BOOL useHardwareAcceleration;
@property (nonatomic, assign) BOOL useCorrectAspectRatio;
@property (nonatomic, assign) BOOL useIntegerScaling;
@property (nonatomic, assign) NSInteger scalingTypeIndex; // 0: sharp, 1: fuzzy, 2: pixel
@property (nonatomic, assign) BOOL enableSound;
@property (nonatomic, assign) BOOL enableMusic;
@property (nonatomic, assign) BOOL enableReplay;
@property (nonatomic, assign) NSInteger controlModeIndex; // 0: ergonomic pad, 1: compact pad, 2: hardware/hidden

// Launch Parameters
@property (nonatomic, assign) BOOL flagMegahit;
@property (nonatomic, assign) BOOL flagStartLevelEnabled;
@property (nonatomic, assign) NSInteger startLevel; // 0..15
@property (nonatomic, assign) BOOL flagMute;
@property (nonatomic, assign) BOOL flagPlayDemo;
@property (nonatomic, assign) BOOL flagDirectDraw;
@property (nonatomic, assign) BOOL flagRecord;
@property (nonatomic, copy) NSString *extraArguments;

@property (nonatomic, strong) UITextField *extraArgsField;

@end

@implementation LauncherViewController

- (void)viewDidLoad {
    [super viewDidLoad];

    self.title = @"SDLPoP Launcher";
    [SDLPoPBridge prepareWritableWorkspaceIfNeeded];

    [self loadPreferences];
    [self reloadModList];

    UIBarButtonItem *refreshBtn = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh
                                                                                target:self
                                                                                action:@selector(onRefreshModsTapped)];
    self.navigationItem.leftBarButtonItem = refreshBtn;

    UIBarButtonItem *launchBtn = [[UIBarButtonItem alloc] initWithTitle:@"Launch"
                                                                  style:UIBarButtonItemStyleDone
                                                                 target:self
                                                                 action:@selector(onLaunchTapped)];
    self.navigationItem.rightBarButtonItem = launchBtn;

    [self buildLaunchFooterView];
}

- (void)buildLaunchFooterView {
    UIView *footer = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, self.tableView.bounds.size.width, 76.0f)];
    footer.autoresizingMask = UIViewAutoresizingFlexibleWidth;

    UIButton *button = [UIButton buttonWithType:UIButtonTypeRoundedRect];
    button.frame = CGRectMake(16.0f, 12.0f, footer.bounds.size.width - 32.0f, 46.0f);
    button.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    button.titleLabel.font = [UIFont boldSystemFontOfSize:17.0f];
    [button setTitle:@"Launch SDLPoP Engine" forState:UIControlStateNormal];
    [button addTarget:self action:@selector(onLaunchTapped) forControlEvents:UIControlEventTouchUpInside];
    [footer addSubview:button];

    self.tableView.tableFooterView = footer;
}

#pragma mark - Preferences & Mod Discovery

- (void)loadPreferences {
    NSUserDefaults *prefs = [NSUserDefaults standardUserDefaults];
    NSDictionary *defaults = @{
        kPrefSelectedMod: @"",
        kPrefHwAccel: @(YES),
        kPrefAspectRatio: @(YES),
        kPrefIntegerScaling: @(NO),
        kPrefScalingType: @(0),
        kPrefEnableSound: @(YES),
        kPrefEnableMusic: @(YES),
        kPrefEnableReplay: @(YES),
        kPrefControlMode: @(0),
        kPrefMegahit: @(NO),
        kPrefStartLevelEnabled: @(NO),
        kPrefStartLevel: @(1),
        kPrefMute: @(NO),
        kPrefPlayDemo: @(NO),
        kPrefDraw: @(NO),
        kPrefRecord: @(NO),
        kPrefExtraArgs: @""
    };
    [prefs registerDefaults:defaults];

    self.selectedModFolder = [prefs stringForKey:kPrefSelectedMod] ?: @"";
    self.useHardwareAcceleration = [prefs boolForKey:kPrefHwAccel];
    self.useCorrectAspectRatio = [prefs boolForKey:kPrefAspectRatio];
    self.useIntegerScaling = [prefs boolForKey:kPrefIntegerScaling];
    self.scalingTypeIndex = [prefs integerForKey:kPrefScalingType];
    self.enableSound = [prefs boolForKey:kPrefEnableSound];
    self.enableMusic = [prefs boolForKey:kPrefEnableMusic];
    self.enableReplay = [prefs boolForKey:kPrefEnableReplay];
    self.controlModeIndex = [prefs integerForKey:kPrefControlMode];

    self.flagMegahit = [prefs boolForKey:kPrefMegahit];
    self.flagStartLevelEnabled = [prefs boolForKey:kPrefStartLevelEnabled];
    self.startLevel = [prefs integerForKey:kPrefStartLevel];
    self.flagMute = [prefs boolForKey:kPrefMute];
    self.flagPlayDemo = [prefs boolForKey:kPrefPlayDemo];
    self.flagDirectDraw = [prefs boolForKey:kPrefDraw];
    self.flagRecord = [prefs boolForKey:kPrefRecord];
    self.extraArguments = [prefs stringForKey:kPrefExtraArgs] ?: @"";
}

- (void)savePreferences {
    NSUserDefaults *prefs = [NSUserDefaults standardUserDefaults];
    [prefs setObject:(self.selectedModFolder ?: @"") forKey:kPrefSelectedMod];
    [prefs setBool:self.useHardwareAcceleration forKey:kPrefHwAccel];
    [prefs setBool:self.useCorrectAspectRatio forKey:kPrefAspectRatio];
    [prefs setBool:self.useIntegerScaling forKey:kPrefIntegerScaling];
    [prefs setInteger:self.scalingTypeIndex forKey:kPrefScalingType];
    [prefs setBool:self.enableSound forKey:kPrefEnableSound];
    [prefs setBool:self.enableMusic forKey:kPrefEnableMusic];
    [prefs setBool:self.enableReplay forKey:kPrefEnableReplay];
    [prefs setInteger:self.controlModeIndex forKey:kPrefControlMode];

    [prefs setBool:self.flagMegahit forKey:kPrefMegahit];
    [prefs setBool:self.flagStartLevelEnabled forKey:kPrefStartLevelEnabled];
    [prefs setInteger:self.startLevel forKey:kPrefStartLevel];
    [prefs setBool:self.flagMute forKey:kPrefMute];
    [prefs setBool:self.flagPlayDemo forKey:kPrefPlayDemo];
    [prefs setBool:self.flagDirectDraw forKey:kPrefDraw];
    [prefs setBool:self.flagRecord forKey:kPrefRecord];
    [prefs setObject:(self.extraArguments ?: @"") forKey:kPrefExtraArgs];
    [prefs synchronize];
}

- (void)reloadModList {
    self.availableMods = [NSMutableArray array];
    // Index 0 is always Vanilla DOS assets
    [self.availableMods addObject:@{ @"title": @"Original DOS (Vanilla)", @"folder": @"" }];

    NSArray *discovered = [SDLPoPBridge discoveredModFolders];
    for (NSString *folderName in discovered) {
        [self.availableMods addObject:@{ @"title": folderName, @"folder": folderName }];
    }
}

- (void)onRefreshModsTapped {
    [self reloadModList];
    [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:LauncherSectionMod]
                  withRowAnimation:UITableViewRowAnimationAutomatic];
}

#pragma mark - Launch Argument Assembly

- (NSArray *)assembledLaunchArguments {
    NSMutableArray *args = [NSMutableArray array];

    if (self.selectedModFolder.length > 0) {
        [args addObject:@"mod"];
        [args addObject:self.selectedModFolder];
    }
    if (self.flagMegahit) {
        [args addObject:@"megahit"];
    }
    if (self.flagStartLevelEnabled) {
        NSInteger lvl = MAX(0, MIN(15, self.startLevel));
        if (self.flagRecord) {
            [args addObject:@"record"];
        }
        [args addObject:[NSString stringWithFormat:@"%ld", (long)lvl]];
    } else if (self.flagRecord) {
        [args addObject:@"record"];
    }
    if (self.flagMute) {
        [args addObject:@"mute"];
    }
    if (self.flagPlayDemo) {
        [args addObject:@"playdemo"];
    }
    if (self.flagDirectDraw) {
        [args addObject:@"draw"];
    }

    NSString *trimmedExtra = [self.extraArguments stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmedExtra.length > 0) {
        NSArray *parts = [trimmedExtra componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        for (NSString *token in parts) {
            if (token.length > 0) {
                [args addObject:token];
            }
        }
    }

    return [args copy];
}

- (void)onLaunchTapped {
    [self.extraArgsField resignFirstResponder];
    [self savePreferences];

    NSArray *scalingNames = @[ @"sharp", @"fuzzy", @"pixel" ];
    NSString *scalingStr = scalingNames[MAX(0, MIN(2, self.scalingTypeIndex))];

    [SDLPoPBridge writeDisplaySettingsWithHardwareAccel:self.useHardwareAcceleration
                                     correctAspectRatio:self.useCorrectAspectRatio
                                         integerScaling:self.useIntegerScaling
                                            scalingType:scalingStr
                                            enableSound:self.enableSound
                                            enableMusic:self.enableMusic
                                           enableReplay:self.enableReplay];

    NSArray *launchArgs = [self assembledLaunchArguments];
    [self.delegate startSDLPoPEngineWithArguments:launchArgs
                                      controlMode:self.controlModeIndex];
}

#pragma mark - UITableViewDataSource

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return LauncherSectionCount;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    switch (section) {
        case LauncherSectionMod:            return @"Game Mods (/var/mobile/Documents/SDLPoP/mods)";
        case LauncherSectionDisplay:        return @"Display & Audio (SDLPoP.ini)";
        case LauncherSectionParameters:     return @"Launch Parameters (argv)";
        case LauncherSectionCommandPreview: return @"Assembled Invocation";
        default:                            return nil;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == LauncherSectionMod) {
        return @"Copy mod folders into /var/mobile/Documents/SDLPoP/mods via SSH, iFile, or Filza.";
    }
    if (section == LauncherSectionParameters) {
        return @"Replaces CLI arguments on iOS 6 without requiring MobileTerminal.";
    }
    return nil;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    switch (section) {
        case LauncherSectionMod:            return (NSInteger)self.availableMods.count;
        case LauncherSectionDisplay:        return 8;
        case LauncherSectionParameters:     return 8;
        case LauncherSectionCommandPreview: return 1;
        default:                            return 0;
    }
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == LauncherSectionMod) {
        static NSString *modCellId = @"ModCell";
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:modCellId];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:modCellId];
        }
        NSDictionary *item = self.availableMods[(NSUInteger)indexPath.row];
        NSString *folder = item[@"folder"];
        cell.textLabel.text = item[@"title"];
        cell.detailTextLabel.text = folder.length > 0 ? [NSString stringWithFormat:@"mod %@", folder] : @"Default data/ directory";
        cell.accessoryType = [folder isEqualToString:self.selectedModFolder]
            ? UITableViewCellAccessoryCheckmark
            : UITableViewCellAccessoryNone;
        return cell;
    }

    if (indexPath.section == LauncherSectionDisplay) {
        if (indexPath.row == 3) {
            static NSString *segCellId = @"ScalingCell";
            UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:segCellId];
            if (!cell) {
                cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:segCellId];
                cell.selectionStyle = UITableViewCellSelectionStyleNone;
                cell.textLabel.text = @"Scaling";
                UISegmentedControl *seg = [[UISegmentedControl alloc] initWithItems:@[ @"Sharp", @"Fuzzy", @"Pixel" ]];
                seg.segmentedControlStyle = UISegmentedControlStyleBar;
                seg.frame = CGRectMake(0.0f, 0.0f, 180.0f, 30.0f);
                [seg addTarget:self action:@selector(onScalingChanged:) forControlEvents:UIControlEventValueChanged];
                cell.accessoryView = seg;
            }
            UISegmentedControl *seg = (UISegmentedControl *)cell.accessoryView;
            seg.selectedSegmentIndex = self.scalingTypeIndex;
            return cell;
        }

        if (indexPath.row == 7) {
            static NSString *ctrlCellId = @"ControlModeCell";
            UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:ctrlCellId];
            if (!cell) {
                cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:ctrlCellId];
                cell.selectionStyle = UITableViewCellSelectionStyleNone;
                cell.textLabel.text = @"Controls";
                UISegmentedControl *seg = [[UISegmentedControl alloc] initWithItems:@[ @"Pad", @"Compact", @"Off" ]];
                seg.segmentedControlStyle = UISegmentedControlStyleBar;
                seg.frame = CGRectMake(0.0f, 0.0f, 180.0f, 30.0f);
                [seg addTarget:self action:@selector(onControlModeChanged:) forControlEvents:UIControlEventValueChanged];
                cell.accessoryView = seg;
            }
            UISegmentedControl *seg = (UISegmentedControl *)cell.accessoryView;
            seg.selectedSegmentIndex = MAX(0, MIN(2, self.controlModeIndex));
            return cell;
        }

        UITableViewCell *cell = [self reusableSwitchCellForTableView:tableView tag:(100 + indexPath.row)];
        UISwitch *sw = (UISwitch *)cell.accessoryView;
        switch (indexPath.row) {
            case 0:
                cell.textLabel.text = @"OpenGL ES 2.0 Acceleration";
                sw.on = self.useHardwareAcceleration;
                break;
            case 1:
                cell.textLabel.text = @"Correct 4:3 Aspect Ratio";
                sw.on = self.useCorrectAspectRatio;
                break;
            case 2:
                cell.textLabel.text = @"Integer Scaling";
                sw.on = self.useIntegerScaling;
                break;
            case 4:
                cell.textLabel.text = @"Enable Sound Effects";
                sw.on = self.enableSound;
                break;
            case 5:
                cell.textLabel.text = @"Enable Music (OPL3 / OGG)";
                sw.on = self.enableMusic;
                break;
            case 6:
                cell.textLabel.text = @"Enable Replay Recording";
                sw.on = self.enableReplay;
                break;
            default:
                break;
        }
        return cell;
    }

    if (indexPath.section == LauncherSectionParameters) {
        if (indexPath.row == 2) {
            static NSString *stepperCellId = @"LevelStepperCell";
            UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:stepperCellId];
            if (!cell) {
                cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:stepperCellId];
                cell.selectionStyle = UITableViewCellSelectionStyleNone;
                UIStepper *stepper = [[UIStepper alloc] init];
                stepper.minimumValue = 0.0;
                stepper.maximumValue = 15.0;
                stepper.stepValue = 1.0;
                [stepper addTarget:self action:@selector(onLevelStepperChanged:) forControlEvents:UIControlEventValueChanged];
                cell.accessoryView = stepper;
            }
            UIStepper *stepper = (UIStepper *)cell.accessoryView;
            stepper.value = (double)self.startLevel;
            stepper.enabled = self.flagStartLevelEnabled;
            cell.textLabel.text = [NSString stringWithFormat:@"Target Level: %ld", (long)self.startLevel];
            cell.textLabel.textColor = self.flagStartLevelEnabled ? [UIColor blackColor] : [UIColor grayColor];
            return cell;
        }

        if (indexPath.row == 7) {
            static NSString *fieldCellId = @"ExtraArgsCell";
            UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:fieldCellId];
            if (!cell) {
                cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:fieldCellId];
                cell.selectionStyle = UITableViewCellSelectionStyleNone;
                UITextField *tf = [[UITextField alloc] initWithFrame:CGRectMake(14.0f, 6.0f, cell.contentView.bounds.size.width - 28.0f, 32.0f)];
                tf.autoresizingMask = UIViewAutoresizingFlexibleWidth;
                tf.placeholder = @"Extra flags (e.g. --screenshot)";
                tf.autocorrectionType = UITextAutocorrectionTypeNo;
                tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
                tf.clearButtonMode = UITextFieldViewModeWhileEditing;
                tf.returnKeyType = UIReturnKeyDone;
                tf.font = [UIFont fontWithName:@"Courier" size:14.0f];
                tf.delegate = self;
                [tf addTarget:self action:@selector(onExtraArgsChanged:) forControlEvents:UIControlEventEditingChanged];
                [cell.contentView addSubview:tf];
                self.extraArgsField = tf;
            }
            self.extraArgsField.text = self.extraArguments;
            return cell;
        }

        UITableViewCell *cell = [self reusableSwitchCellForTableView:tableView tag:(200 + indexPath.row)];
        UISwitch *sw = (UISwitch *)cell.accessoryView;
        switch (indexPath.row) {
            case 0:
                cell.textLabel.text = @"megahit (Unlock Cheats)";
                sw.on = self.flagMegahit;
                break;
            case 1:
                cell.textLabel.text = @"Start on Specific Level";
                sw.on = self.flagStartLevelEnabled;
                break;
            case 3:
                cell.textLabel.text = @"mute (Disable All Audio)";
                sw.on = self.flagMute;
                break;
            case 4:
                cell.textLabel.text = @"playdemo (Playable Demo)";
                sw.on = self.flagPlayDemo;
                break;
            case 5:
                cell.textLabel.text = @"draw (Direct Framebuffer)";
                sw.on = self.flagDirectDraw;
                break;
            case 6:
                cell.textLabel.text = @"record (Record .P1R Replay)";
                sw.on = self.flagRecord;
                break;
            default:
                break;
        }
        return cell;
    }

    // Command preview row
    static NSString *previewId = @"CmdPreviewCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:previewId];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:previewId];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.textLabel.font = [UIFont fontWithName:@"Courier-Bold" size:13.0f];
        cell.textLabel.numberOfLines = 0;
    }
    NSArray *args = [self assembledLaunchArguments];
    NSString *joined = args.count > 0 ? [args componentsJoinedByString:@" "] : @"(no flags)";
    cell.textLabel.text = [NSString stringWithFormat:@"./prince %@", joined];
    return cell;
}

- (UITableViewCell *)reusableSwitchCellForTableView:(UITableView *)tableView tag:(NSInteger)tag {
    static NSString *switchCellId = @"SwitchCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:switchCellId];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:switchCellId];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        UISwitch *sw = [[UISwitch alloc] initWithFrame:CGRectZero];
        [sw addTarget:self action:@selector(onSwitchToggled:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = sw;
    }
    cell.accessoryView.tag = tag;
    return cell;
}

#pragma mark - UITableViewDelegate

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == LauncherSectionMod) {
        NSDictionary *item = self.availableMods[(NSUInteger)indexPath.row];
        self.selectedModFolder = item[@"folder"];
        [self savePreferences];
        [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:LauncherSectionMod]
                      withRowAnimation:UITableViewRowAnimationNone];
        [self reloadCommandPreview];
    }
}

#pragma mark - Control Handlers

- (void)onSwitchToggled:(UISwitch *)sender {
    switch (sender.tag) {
        case 100: self.useHardwareAcceleration = sender.on; break;
        case 101: self.useCorrectAspectRatio = sender.on; break;
        case 102: self.useIntegerScaling = sender.on; break;
        case 104: self.enableSound = sender.on; break;
        case 105: self.enableMusic = sender.on; break;
        case 106: self.enableReplay = sender.on; break;

        case 200: self.flagMegahit = sender.on; break;
        case 201:
            self.flagStartLevelEnabled = sender.on;
            [self.tableView reloadRowsAtIndexPaths:@[[NSIndexPath indexPathForRow:2 inSection:LauncherSectionParameters]]
                                  withRowAnimation:UITableViewRowAnimationNone];
            break;
        case 203: self.flagMute = sender.on; break;
        case 204: self.flagPlayDemo = sender.on; break;
        case 205: self.flagDirectDraw = sender.on; break;
        case 206: self.flagRecord = sender.on; break;
        default: break;
    }
    [self savePreferences];
    [self reloadCommandPreview];
}

- (void)onScalingChanged:(UISegmentedControl *)sender {
    self.scalingTypeIndex = sender.selectedSegmentIndex;
    [self savePreferences];
}

- (void)onControlModeChanged:(UISegmentedControl *)sender {
    self.controlModeIndex = sender.selectedSegmentIndex;
    [self savePreferences];
}

- (void)onLevelStepperChanged:(UIStepper *)sender {
    self.startLevel = (NSInteger)sender.value;
    [self savePreferences];
    [self.tableView reloadRowsAtIndexPaths:@[[NSIndexPath indexPathForRow:2 inSection:LauncherSectionParameters]]
                          withRowAnimation:UITableViewRowAnimationNone];
    [self reloadCommandPreview];
}

- (void)onExtraArgsChanged:(UITextField *)sender {
    self.extraArguments = sender.text ?: @"";
    [self reloadCommandPreview];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    [self savePreferences];
    return YES;
}

- (void)reloadCommandPreview {
    [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:LauncherSectionCommandPreview]
                  withRowAnimation:UITableViewRowAnimationNone];
}

@end
