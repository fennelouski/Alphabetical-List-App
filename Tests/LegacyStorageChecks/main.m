#import <Foundation/Foundation.h>
#import "ALULegacyStoragePolicy.h"

static NSUInteger passes;
static void check(BOOL condition, NSString *name) {
    if (!condition) {
        fprintf(stderr, "FAIL: %s\n", name.UTF8String);
        exit(1);
    }
    passes++;
    printf("PASS: %s\n", name.UTF8String);
}

int main(void) {
    @autoreleasepool {
        BOOL malformed = YES;
        check(ALULegacyReadTitles(nil, &malformed).count == 0 && !malformed, @"First launch has a safe empty index");
        check(ALULegacyReadTitles(@17, &malformed).count == 0 && malformed, @"Non-string index is not treated as an empty library");
        check(ALULegacyReadTitles(@[], &malformed).count == 0 && malformed, @"Collection index is held for recovery");
        check(ALULegacyReadTitles(@"", &malformed).count == 0 && !malformed, @"Explicit empty index is valid");
        NSArray *titles = @[@"Café ☕️", @"Family 👨‍👩‍👧‍👦", @"日本語", @"Empty"];
        NSString *index = ALULegacyEncodeTitles(titles);
        check([ALULegacyReadTitles(index, &malformed) isEqualToArray:titles] && !malformed, @"Legacy exact separator round trip, including emoji and Japanese");
        NSString *withRepeated = [index stringByAppendingFormat:@"%@%@%@", ALULegacyTitleSeparator, titles.firstObject, ALULegacyTitleSeparator];
        check([ALULegacyReadTitles(withRepeated, &malformed) isEqualToArray:titles], @"Trailing delimiters and exact duplicates need no delete");
        NSArray *canonicalTwins = @[@"Cafe\u0301", @"Café"];
        check(ALULegacyReadTitles(ALULegacyEncodeTitles(canonicalTwins), &malformed).count == 2, @"Canonically equivalent spellings are not discarded while parsing");
        check(!ALULegacyKeysCanBeOwnedByTitles(canonicalTwins), @"Distinct legacy bytes cannot alias one Swift metadata identity");

        NSMutableDictionary *prefs = [@{ALULegacyIndexKey:index,
            @"Café ☕️": @"é\n東京 🧪", @"Family 👨‍👩‍👧‍👦": @"Family note",
            @"日本語": @"日記", @"Empty": @"",
            @"ALURichText::日本語": [NSData dataWithBytes:"RTFD" length:4],
            @"Café ☕️listModeEnabled": @YES, @"Café ☕️cardStyle": @"simple",
            @"Café ☕️radiusInMetersK£y": @125.0, @"Café ☕️addressStringK£y": @"A place"
        } mutableCopy];
        NSDictionary *before = [prefs copy];
        ALULegacyValueLookup lookup = ^id(NSString *key) { return prefs[key]; };
        check(ALULegacyCanOpenWritableIndex(titles, lookup), @"Normal legacy notes, rich data, reminders and per-note settings remain writable");
        check([prefs isEqualToDictionary:before], @"Opening and validating did not modify any original value");
        check(ALULegacyCanCreateTitle(@"A new note 💡", titles, lookup), @"Normal multilingual title remains available");
        check(ALULegacyCanCreateTitle(@"Coffee / Tea + 100%", titles, lookup), @"Ordinary punctuation remains available");
        check(!ALULegacyCanCreateTitle(@"Café ☕️", titles, lookup), @"Exact existing title is rejected");
        check(!ALULegacyCanCreateTitle(@"", titles, lookup), @"Empty title is rejected");
        check(!ALULegacyCanCreateTitle(@"  ", titles, lookup), @"Whitespace-only title is rejected");
        check(!ALULegacyCanCreateTitle(@"two\nlines", titles, lookup), @"Interior control character rejected before raw storage");
        check(!ALULegacyCanCreateTitle([@"a" stringByAppendingString:ALULegacyTitleSeparator], titles, lookup), @"A pasted legacy index delimiter cannot create phantom notes");
        check(!ALULegacyCanCreateTitle(ALULegacyIndexKey, titles, lookup), @"Master index key cannot be a new note name");
        check(!ALULegacyCanCreateTitle(@"ALURichText::Old note", titles, lookup), @"Rich-text namespace cannot become a note body");
        check(!ALULegacyCanCreateTitle(@"ALUNearbyLastNotification:123", titles, lookup), @"Reminder cooldown namespace is reserved");
        check(!ALULegacyCanCreateTitle(@"ALUNearbyRemindersEnabled", titles, lookup), @"Nearby opt-in preference cannot be a note");
        check(!ALULegacyCanCreateTitle(@"Month Of Easter In Year 2027", titles, lookup), @"Generated date-cache keys are reserved");
        check(!ALULegacyCanCreateTitle(@"AppleLanguages", titles, lookup), @"System settings cannot be overwritten");
        check(!ALULegacyCanCreateTitle(@"AtoZNearby:shop", titles, lookup), @"Automatic geofence identifier namespace is reserved");
        check(!ALULegacyCanCreateTitle(@"Café ☕️listModeEnabled", titles, lookup), @"Note body cannot alias another note's setting even if not yet populated");
        check(!ALULegacyCanCreateTitle(@"Café ☕️longitudeCoordinateK£y", titles, lookup), @"Note body cannot alias another note's place coordinate");
        check(!ALULegacyCanCreateTitle(@"Shopping", @[@"ShoppingcardStyle"], lookup), @"Prospective setting cannot overwrite another note body");
        check(!ALULegacyCanCreateTitle(@"Shopping", @[@"ShoppingradiusInMetersK£y"], lookup), @"Prospective radius cannot overwrite another note body");

        prefs[@"Orphan"] = @"Unindexed recovered note";
        check(!ALULegacyCanCreateTitle(@"Orphan", titles, lookup), @"Orphaned note content never overwritten");
        prefs[@"ALURichText::Rich only"] = [NSData dataWithBytes:"x" length:1];
        check(!ALULegacyCanCreateTitle(@"Rich only", titles, lookup), @"Unindexed rich payload never overwritten");
        check(ALULegacyCanOpenWritableIndex(@[@"Rich only"], lookup), @"A valid rich-only note is preserved");
        prefs[@"OthercardStyle"] = @"Custom";
        check(!ALULegacyCanCreateTitle(@"Other", titles, lookup), @"Orphaned metadata never inherited by unrelated new note");
        prefs[@"Some local color"] = @"112233";
        check(!ALULegacyCanCreateTitle(@"Some local color", titles, lookup), @"Other raw defaults are not replaced");
        check(!ALULegacyCanOpenWritableIndex(@[@"Unknown"], lookup), @"Missing body plus missing rich payload requires recovery");
        prefs[@"Collision"] = @YES;
        check(!ALULegacyCanOpenWritableIndex(@[@"Collision"], lookup), @"A non-string plain body cannot be treated as text");
        prefs[@"Collision"] = @"Valid body";
        prefs[@"ALURichText::Collision"] = @"Wrong type";
        check(!ALULegacyCanOpenWritableIndex(@[@"Collision"], lookup), @"A malformed rich value remains untouched");
        [prefs removeObjectForKey:@"ALURichText::Collision"];
        prefs[@"CollisionradiusInMetersK£y"] = @"Wrong type";
        check(!ALULegacyCanOpenWritableIndex(@[@"Collision"], lookup), @"Malformed radius is not read as metadata");
        check(!ALULegacyCanOpenWritableIndex(@[@"Shopping", @"ShoppingcardStyle"], lookup), @"Previously colliding titles are held rather than rewritten");
        check(!ALULegacyCanOpenWritableIndex(@[ALULegacyIndexKey], lookup), @"Previously unsafe master index title is held");
        check([prefs[@"Orphan"] isEqualToString:@"Unindexed recovered note"] &&
              [prefs[@"ALURichText::Rich only"] isEqualToData:[NSData dataWithBytes:"x" length:1]],
              @"Repeated unsafe attempts never mutate originals");

        printf("%lu legacy-storage policy checks passed.\n", (unsigned long)passes);
    }
}
