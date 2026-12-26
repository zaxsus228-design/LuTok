// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from TikTok God, copyright 2020 Hao Nguyen.
// CTCarrier approach credited upstream to chenxk-j.
#import <UIKit/UIKit.h>
#import <CoreTelephony/CoreTelephony.h>
#import <objc/runtime.h>
#import "LuTok-Swift.h"

static NSDictionary *region(void) {
    return [[NSUserDefaults standardUserDefaults] dictionaryForKey:@"LuTok.region"];
}

%hook CTCarrier
- (NSString *)mobileCountryCode { return region()[@"mcc"] ?: %orig; }
- (NSString *)isoCountryCode { return region()[@"code"] ?: %orig; }
- (NSString *)mobileNetworkCode { return region()[@"mnc"] ?: %orig; }
%end

%hook TTKStoreRegionService
- (id)storeRegion { return region()[@"code"] ?: %orig; }
%end

%hook TIKTOKRegionManager
+ (NSString *)systemRegion { return region()[@"code"] ?: %orig; }
%end

%hook AWEFeedCellViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    if ([self isKindOfClass:UIViewController.class]) {
        [LTPanel addButtonTo:((UIViewController *)self).view];
    }
}
- (void)viewDidDisappear:(BOOL)animated {
    %orig;
    if ([self isKindOfClass:UIViewController.class]) {
        [LTPanel stopHiddenVideoIn:((UIViewController *)self).viewIfLoaded];
    }
}
%end

%hook TTKPublishPageViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    if ([self isKindOfClass:UIViewController.class]) {
        [LTPanel addCollabTo:((UIViewController *)self).view];
    }
}
%end

%hook AWEIMStickerCollectionCell
- (void)didMoveToWindow {
    %orig;
    if ([self isKindOfClass:UICollectionViewCell.class]) {
        [LTPanel prepareSticker:(UICollectionViewCell *)self];
    }
}
%end

%ctor {
    @autoreleasepool {
        if (@available(iOS 26.0, *)) {
            %init;
            dispatch_async(dispatch_get_main_queue(), ^{
                [LTPanel install];
            });
        }
    }
}
