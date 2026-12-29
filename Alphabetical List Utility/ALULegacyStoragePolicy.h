#pragma once
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// The shipping app still reads the original preferences. Keep its exact keys
// while preventing new names from aliasing a note, setting, or recovery copy.
// A separately tested UUID archive pilot does not mutate live preferences.
static NSString *const ALULegacyIndexKey = @"M@$teR I1$7 K3yY";
static NSString *const ALULegacyTitleSeparator = @"%&&^AB)*971";

static inline NSString * _Nullable ALUCleanListTitle(NSString * _Nullable title) {
    return [title stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

static inline NSArray<NSString *> *ALULegacyNotePreferenceSuffixes(void) {
    return @[@"listModeEnabled", @"alphabetizeEnabled", @"showImageInList", @"useWebIcon",
             @"cardStyle", @"cardStyleListIntensity", @"cardStyleEditorIntensity",
             @"latitudeCoordinateK£y", @"longitudeCoordinateK£y", @"radiusInMetersK£y",
             @"notifyOnEntryK£y", @"notificationEnabledK£y", @"addressStringK£y"];
}

static inline NSArray<NSString *> *ALULegacyNoteKeys(NSString *title) {
    if (!title.length) return @[];
    NSMutableArray *keys = [NSMutableArray arrayWithObjects:title, [@"ALURichText::" stringByAppendingString:title], nil];
    for (NSString *suffix in ALULegacyNotePreferenceSuffixes()) {
        [keys addObject:[title stringByAppendingString:suffix]];
    }
    return keys;
}

static inline BOOL ALULegacyIsReservedKey(NSString *key) {
    if ([@[ALULegacyIndexKey, @"userLocationLatitudeK£y", @"userLocationLongitudeK£y",
           @"PreviousErros K£y", @"Use Card Vi£w K3Y",
           @"This is my font size Key and don't forget that I like Tacos",
           @"This is my font size Key for changing the font size of the card view",
           @"namesOfUserColorsSeparatedByCommas", @"ALUNearbyRemindersEnabled", @"ALUNearbyPlaces.v1",
           @"AppleLanguages", @"AppleLocale"] containsObject:key]) return YES;
    for (NSString *prefix in @[@"Month Of Easter In Year ", @"Day Of Easter In Year ",
                               @"ALUNearbyLastNotification:", @"AtoZNearby:"]) {
        if ([key hasPrefix:prefix]) return YES;
    }
    return NO;
}

static inline BOOL ALULegacyValidTitleSyntax(NSString * _Nullable title) {
    return title.length > 0 && [ALUCleanListTitle(title) isEqualToString:title] &&
           ![title containsString:ALULegacyTitleSeparator] &&
           [title rangeOfCharacterFromSet:[NSCharacterSet characterSetWithRange:NSMakeRange(0, 32)]].location == NSNotFound &&
           !ALULegacyIsReservedKey(title) && ![title hasPrefix:@"ALURichText::"];
}

// A malformed value is not a blank library. Parsing never repairs or writes it.
// A trailing separator and duplicate exact keys were ordinary legacy output.
static inline NSArray<NSString *> *ALULegacyReadTitles(id _Nullable storedIndex, BOOL * _Nullable malformed) {
    if (malformed) *malformed = storedIndex && ![storedIndex isKindOfClass:NSString.class];
    if (![storedIndex isKindOfClass:NSString.class]) return @[];
    NSMutableArray<NSString *> *titles = [NSMutableArray array];
    NSMutableSet<NSData *> *rawTitles = [NSMutableSet set];
    for (NSString *title in [(NSString *)storedIndex componentsSeparatedByString:ALULegacyTitleSeparator]) {
        if (!title.length) continue;
        NSData *bytes = [title dataUsingEncoding:NSUTF8StringEncoding allowLossyConversion:NO];
        if (!bytes) {
            if (malformed) *malformed = YES;
            continue;
        }
        if ([rawTitles containsObject:bytes]) continue;
        [rawTitles addObject:bytes];
        [titles addObject:title];
    }
    return titles;
}

static inline NSString *ALULegacyEncodeTitles(NSArray<NSString *> *titles) {
    // Stay readable by earlier builds; a valid empty index is the empty string.
    if (!titles.count) return @"";
    return [[titles componentsJoinedByString:ALULegacyTitleSeparator] stringByAppendingString:ALULegacyTitleSeparator];
}

typedef id _Nullable (^ALULegacyValueLookup)(NSString *key);

// Foundation/Swift differ in how equivalent Unicode spellings compare. Never
// let two visually equivalent spellings share the metadata/attachment index.
static inline BOOL ALULegacyKeysCanBeOwnedByTitles(NSArray<NSString *> *titles) {
    NSMutableSet<NSString *> *keys = [NSMutableSet set];
    for (NSString *title in titles) {
        if (!ALULegacyValidTitleSyntax(title)) return NO;
        for (NSString *key in ALULegacyNoteKeys(title)) {
            NSString *canonical = [key precomposedStringWithCanonicalMapping];
            if (ALULegacyIsReservedKey(canonical) || [keys containsObject:canonical]) return NO;
            [keys addObject:canonical];
        }
    }
    return YES;
}

// Validate before opening a writable library. Missing or mis-typed values may
// be an interrupted save or index delimiter collision, not an empty note.
static inline BOOL ALULegacyCanOpenWritableIndex(NSArray<NSString *> *titles, ALULegacyValueLookup lookup) {
    if (!ALULegacyKeysCanBeOwnedByTitles(titles)) return NO;
    for (NSString *title in titles) {
        id body = lookup(title);
        id rich = lookup([@"ALURichText::" stringByAppendingString:title]);
        if ((body && ![body isKindOfClass:NSString.class]) ||
            (rich && ![rich isKindOfClass:NSData.class]) ||
            (!body && !rich)) return NO;
        for (NSString *suffix in ALULegacyNotePreferenceSuffixes()) {
            id value = lookup([title stringByAppendingString:suffix]);
            if (!value) continue;
            BOOL stringField = [suffix isEqualToString:@"cardStyle"] || [suffix isEqualToString:@"addressStringK£y"];
            if (stringField ? ![value isKindOfClass:NSString.class] : ![value isKindOfClass:NSNumber.class]) return NO;
        }
    }
    return YES;
}

// Check all prospective slots, both directions, including old unindexed bytes.
// The caller has not touched the live index or data when this returns NO.
static inline BOOL ALULegacyCanCreateTitle(NSString * _Nullable title, NSArray<NSString *> *existing, ALULegacyValueLookup lookup) {
    if (!title || !ALULegacyValidTitleSyntax(title) || [existing containsObject:title]) return NO;
    if (!ALULegacyKeysCanBeOwnedByTitles([existing arrayByAddingObject:title])) return NO;
    for (NSString *key in ALULegacyNoteKeys(title)) {
        if (lookup(key)) return NO;
    }
    return YES;
}

NS_ASSUME_NONNULL_END
