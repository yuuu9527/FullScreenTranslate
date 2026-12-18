/* Native Foundation fixture scaffold. test-translation-core.py inserts the exact
 * production batching, source-key, and response-parser method bodies at the marker. */
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <stdlib.h>

static unsigned checks;
#define CHECK(condition) do { \
    checks++; \
    if (!(condition)) { \
        fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #condition); \
        abort(); \
    } \
} while (0)

/* The production line model is intentionally reduced to Foundation properties. */
@interface YuFullScreenTranslateLine : NSObject
@property (nonatomic, copy) NSString *src;
@property (nonatomic, copy) NSString *dst;
@property (nonatomic, assign) BOOL translationAvailable;
@end

@implementation YuFullScreenTranslateLine
@end

// Minimal preference shims required by the extracted production 54001 parser branch.
static NSString *yu_fullscreentranslate_cleanCredential(NSString *value) {
    return [value isKindOfClass:[NSString class]] ? value : @"";
}
@interface YuFullScreenTranslateConfig : NSObject
@property (nonatomic, copy) NSString *yu_fullscreentranslate_appId;
@property (nonatomic, copy) NSString *yu_fullscreentranslate_secretKey;
+ (instancetype)yu_fullscreentranslate_shared;
@end
@implementation YuFullScreenTranslateConfig
+ (instancetype)yu_fullscreentranslate_shared { return [self new]; }
@end

@interface YuFullScreenTranslateFixtureResponse : NSObject
@property (nonatomic, copy) NSArray<NSDictionary *> *results;
@property (nonatomic, copy) NSString *error;
+ (instancetype)responseWithResults:(NSArray<NSDictionary *> *)results error:(NSString *)error;
@end

@implementation YuFullScreenTranslateFixtureResponse

+ (instancetype)responseWithResults:(NSArray<NSDictionary *> *)results error:(NSString *)error {
    YuFullScreenTranslateFixtureResponse *response = [self new];
    response.results = results;
    response.error = error;
    return response;
}

@end

@interface YuFullScreenTranslateFixtureCompletion : NSObject
@property (nonatomic, strong) NSArray<YuFullScreenTranslateLine *> *lines;
@property (nonatomic, copy) NSString *error;
@property (nonatomic, assign) NSUInteger calls;
@end

@implementation YuFullScreenTranslateFixtureCompletion
@end

@interface YuFullScreenTranslateFixtureParseCompletion : NSObject
@property (nonatomic, strong) NSArray<NSDictionary *> *results;
@property (nonatomic, copy) NSString *error;
@property (nonatomic, assign) NSUInteger calls;
@end

@implementation YuFullScreenTranslateFixtureParseCompletion
@end

@interface YuFullScreenTranslateFixtureService : NSObject
@property (nonatomic, strong) NSMutableArray<YuFullScreenTranslateFixtureResponse *> *fixtureResponses;
@property (nonatomic, strong) NSMutableArray<NSString *> *sentQueries;
- (void)fixtureEnqueueResults:(NSArray<NSDictionary *> *)results error:(NSString *)error;

/* Declarations keep the extracted production methods independently compilable. */
- (void)yu_fullscreentranslate_translateLines:(NSArray<YuFullScreenTranslateLine *> *)lines
                                        index:(NSUInteger)index
                                         from:(NSString *)from
                                           to:(NSString *)to
                                   completion:(void (^)(NSArray<YuFullScreenTranslateLine *> *, NSString *))completion;
- (NSString *)yu_fullscreentranslate_sourceMatchKey:(NSString *)source;
- (void)yu_fullscreentranslate_parseTextResponse:(NSData *)data
                                      completion:(void (^)(NSArray<NSDictionary *> *, NSString *))completion;
- (NSString *)yu_fullscreentranslate_signatureQueryForText:(NSString *)query;
- (BOOL)yu_fullscreentranslate_shouldRetryCanonicalSignatureForText:(NSString *)query errorCode:(NSInteger)errorCode;
- (void)yu_fullscreentranslate_sendTextQuery:(NSString *)query
                                       from:(NSString *)from
                                         to:(NSString *)to
                                 completion:(void (^)(NSArray<NSDictionary *> *, NSString *))completion;
@end

@implementation YuFullScreenTranslateFixtureService

- (instancetype)init {
    self = [super init];
    if (self) {
        _fixtureResponses = [NSMutableArray array];
        _sentQueries = [NSMutableArray array];
    }
    return self;
}

- (void)fixtureEnqueueResults:(NSArray<NSDictionary *> *)results error:(NSString *)error {
    [self.fixtureResponses addObject:[YuFullScreenTranslateFixtureResponse
        responseWithResults:results error:error]];
}

/* Programmable transport boundary: record only the query and consume one fixture response. */
- (void)yu_fullscreentranslate_sendTextQuery:(NSString *)query
                                       from:(NSString *)from
                                         to:(NSString *)to
                                 completion:(void (^)(NSArray<NSDictionary *> *, NSString *))completion {
    (void)from;
    (void)to;
    [self.sentQueries addObject:query ?: @""];
    YuFullScreenTranslateFixtureResponse *response = self.fixtureResponses.firstObject;
    if (response) {
        [self.fixtureResponses removeObjectAtIndex:0];
    } else {
        response = [YuFullScreenTranslateFixtureResponse responseWithResults:@[] error:nil];
    }
    completion(response.results, response.error);
}

/* Actual production translation batching/matching and parsing methods are inserted here. */
/* PRODUCTION_TRANSLATION_METHODS_INSERTED_HERE */

@end

static YuFullScreenTranslateLine *FixtureLine(NSString *source) {
    YuFullScreenTranslateLine *line = [YuFullScreenTranslateLine new];
    line.src = source;
    line.dst = @"";
    line.translationAvailable = NO;
    return line;
}

static NSString *FixtureRepeat(NSString *unit, NSUInteger count) {
    NSMutableString *value = [NSMutableString stringWithCapacity:count * unit.length];
    for (NSUInteger index = 0; index < count; index++) {
        [value appendString:unit];
    }
    return value;
}

static YuFullScreenTranslateFixtureCompletion *RunTranslation(
    YuFullScreenTranslateFixtureService *service,
    NSArray<YuFullScreenTranslateLine *> *lines) {
    YuFullScreenTranslateFixtureCompletion *capture = [YuFullScreenTranslateFixtureCompletion new];
    [service yu_fullscreentranslate_translateLines:lines
                                             index:0
                                              from:@"auto"
                                                to:@"zh"
                                        completion:^(NSArray<YuFullScreenTranslateLine *> *resultLines, NSString *error) {
        capture.calls++;
        capture.lines = resultLines;
        capture.error = error;
    }];
    return capture;
}

static YuFullScreenTranslateFixtureParseCompletion *RunParse(
    YuFullScreenTranslateFixtureService *service,
    NSString *json) {
    YuFullScreenTranslateFixtureParseCompletion *capture = [YuFullScreenTranslateFixtureParseCompletion new];
    NSData *data = [json dataUsingEncoding:NSUTF8StringEncoding];
    [service yu_fullscreentranslate_parseTextResponse:data
                                           completion:^(NSArray<NSDictionary *> *results, NSString *error) {
        capture.calls++;
        capture.results = results;
        capture.error = error;
    }];
    return capture;
}

static void TestLongQuerySignatureCanonicalization(void) {
    YuFullScreenTranslateFixtureService *service = [YuFullScreenTranslateFixtureService new];
    NSString *shortQuery = @"01234567890123456789";
    NSString *longQuery = @"012345678901234567890";
    CHECK(shortQuery.length == 20);
    CHECK(longQuery.length == 21);
    CHECK([[service yu_fullscreentranslate_signatureQueryForText:shortQuery] isEqualToString:shortQuery]);
    CHECK([[service yu_fullscreentranslate_signatureQueryForText:longQuery]
        isEqualToString:@"0123456789211234567890"]);
    CHECK([[service yu_fullscreentranslate_signatureQueryForText:nil] isEqualToString:@""]);
}

static void TestCanonicalSignatureFallbackDecision(void) {
    YuFullScreenTranslateFixtureService *service = [YuFullScreenTranslateFixtureService new];
    NSString *shortQuery = @"Hello";
    NSString *longQuery = @"012345678901234567890";
    CHECK([service yu_fullscreentranslate_shouldRetryCanonicalSignatureForText:longQuery errorCode:54001]);
    CHECK(![service yu_fullscreentranslate_shouldRetryCanonicalSignatureForText:longQuery errorCode:52000]);
    CHECK(![service yu_fullscreentranslate_shouldRetryCanonicalSignatureForText:shortQuery errorCode:54001]);
    CHECK(![service yu_fullscreentranslate_shouldRetryCanonicalSignatureForText:nil errorCode:54001]);
}

static void TestTwoGroupsFirstSuccessSecondFailure(void) {
    YuFullScreenTranslateFixtureService *service = [YuFullScreenTranslateFixtureService new];
    NSString *firstSource = FixtureRepeat(@"a", 1900);
    YuFullScreenTranslateLine *first = FixtureLine(firstSource);
    YuFullScreenTranslateLine *second = FixtureLine(@"second");
    NSArray *lines = @[first, second];
    [service fixtureEnqueueResults:@[@{ @"src": firstSource, @"dst": @"第一" }] error:nil];
    [service fixtureEnqueueResults:nil error:@"second request failed"];

    YuFullScreenTranslateFixtureCompletion *capture = RunTranslation(service, lines);
    CHECK(capture.calls == 1);
    CHECK(capture.lines == lines); /* later group errors return the same line array */
    CHECK([capture.error isEqualToString:@"second request failed"]);
    CHECK(service.sentQueries.count == 2);
    CHECK([service.sentQueries[0] isEqualToString:firstSource]);
    CHECK([service.sentQueries[1] isEqualToString:@"second"]);
    CHECK(first.translationAvailable && [first.dst isEqualToString:@"第一"]);
    CHECK(!second.translationAvailable && [second.dst isEqualToString:@""]);
    CHECK(service.fixtureResponses.count == 0);
}

static void TestFirstFailure(void) {
    YuFullScreenTranslateFixtureService *service = [YuFullScreenTranslateFixtureService new];
    YuFullScreenTranslateLine *first = FixtureLine(@"first");
    YuFullScreenTranslateLine *second = FixtureLine(@"second");
    NSArray *lines = @[first, second];
    [service fixtureEnqueueResults:nil error:@"first request failed"];

    YuFullScreenTranslateFixtureCompletion *capture = RunTranslation(service, lines);
    CHECK(capture.calls == 1);
    CHECK(capture.lines == lines);
    CHECK([capture.error isEqualToString:@"first request failed"]);
    CHECK(service.sentQueries.count == 1);
    CHECK(!first.translationAvailable && !second.translationAvailable);
}

static void TestOverlongAfterSuccess(void) {
    YuFullScreenTranslateFixtureService *service = [YuFullScreenTranslateFixtureService new];
    YuFullScreenTranslateLine *first = FixtureLine(@"before");
    YuFullScreenTranslateLine *overlong = FixtureLine(FixtureRepeat(@"x", 1901));
    NSArray *lines = @[first, overlong];
    [service fixtureEnqueueResults:@[@{ @"src": @"before", @"dst": @"之前" }] error:nil];

    YuFullScreenTranslateFixtureCompletion *capture = RunTranslation(service, lines);
    CHECK(capture.calls == 1);
    CHECK(capture.lines == lines);
    CHECK(capture.error != nil && [capture.error containsString:@"超过百度通用文本翻译单次请求限制"]);
    CHECK(service.sentQueries.count == 1);
    CHECK([service.sentQueries[0] isEqualToString:@"before"]);
    CHECK(first.translationAvailable && [first.dst isEqualToString:@"之前"]);
    CHECK(!overlong.translationAvailable && [overlong.dst isEqualToString:@""]);
}

static void TestOverlongFirstDoesNotSend(void) {
    YuFullScreenTranslateFixtureService *service = [YuFullScreenTranslateFixtureService new];
    YuFullScreenTranslateLine *overlong = FixtureLine(FixtureRepeat(@"z", 1901));
    NSArray *lines = @[overlong];

    YuFullScreenTranslateFixtureCompletion *capture = RunTranslation(service, lines);
    CHECK(capture.calls == 1);
    CHECK(capture.lines == lines);
    CHECK(capture.error != nil && [capture.error containsString:@"超过百度通用文本翻译单次请求限制"]);
    CHECK(service.sentQueries.count == 0);
    CHECK(!overlong.translationAvailable && [overlong.dst isEqualToString:@""]);
}

static void TestReversedAndDuplicateSources(void) {
    YuFullScreenTranslateFixtureService *service = [YuFullScreenTranslateFixtureService new];
    YuFullScreenTranslateLine *first = FixtureLine(@"same   text");
    YuFullScreenTranslateLine *second = FixtureLine(@"same text");
    YuFullScreenTranslateLine *third = FixtureLine(@"third");
    NSArray *lines = @[first, second, third];
    [service fixtureEnqueueResults:@[
        @{ @"src": @"third", @"dst": @"第三" },
        @{ @"src": @" same\ntext ", @"dst": @"第一个相同" },
        @{ @"src": @"same text", @"dst": @"第二个相同" }
    ] error:nil];

    YuFullScreenTranslateFixtureCompletion *capture = RunTranslation(service, lines);
    CHECK(capture.calls == 1 && capture.error == nil);
    CHECK(first.translationAvailable && [first.dst isEqualToString:@"第一个相同"]);
    CHECK(second.translationAvailable && [second.dst isEqualToString:@"第二个相同"]);
    CHECK(third.translationAvailable && [third.dst isEqualToString:@"第三"]);
    CHECK([[service yu_fullscreentranslate_sourceMatchKey:@"  same\t\n text  "] isEqualToString:@"same text"]);
    CHECK([[service yu_fullscreentranslate_sourceMatchKey:nil] isEqualToString:@""]);
    CHECK([[service yu_fullscreentranslate_sourceMatchKey:@" \n\t "] isEqualToString:@""]);
}

static void TestBlankAndUnmatchedResults(void) {
    YuFullScreenTranslateFixtureService *service = [YuFullScreenTranslateFixtureService new];
    YuFullScreenTranslateLine *first = FixtureLine(@"first");
    YuFullScreenTranslateLine *second = FixtureLine(@"second");
    YuFullScreenTranslateLine *third = FixtureLine(@"third");
    NSArray *lines = @[first, second, third];
    [service fixtureEnqueueResults:@[
        @{ @"src": @"unknown", @"dst": @"不应猜测" },
        @{ @"src": @"second", @"dst": @"" },
        @{ @"src": @"", @"dst": @"空原文" },
        @{ @"src": @"third", @"dst": @"第三" }
    ] error:nil];

    YuFullScreenTranslateFixtureCompletion *capture = RunTranslation(service, lines);
    CHECK(capture.calls == 1 && capture.error == nil);
    CHECK(!first.translationAvailable && [first.dst isEqualToString:@""]);
    CHECK(!second.translationAvailable && [second.dst isEqualToString:@""]);
    CHECK(third.translationAvailable && [third.dst isEqualToString:@"第三"]);
}

static void TestParseInvalidJSONAndAPIErrors(void) {
    YuFullScreenTranslateFixtureService *service = [YuFullScreenTranslateFixtureService new];
    YuFullScreenTranslateFixtureParseCompletion *invalid = RunParse(service, @"not-json");
    CHECK(invalid.calls == 1 && invalid.results == nil);
    CHECK(invalid.error != nil && [invalid.error containsString:@"不是有效JSON"]);

    YuFullScreenTranslateFixtureParseCompletion *api = RunParse(
        service, @"{\"error_code\":52003,\"error_msg\":\"permission denied\"}");
    CHECK(api.calls == 1 && api.results == nil);
    CHECK(api.error != nil && [api.error containsString:@"百度通用文本翻译API错误"]);
    CHECK([api.error containsString:@"permission denied"]);
    CHECK([api.error containsString:@"通用文本翻译API"]);

    YuFullScreenTranslateFixtureParseCompletion *missing = RunParse(
        service, @"{\"error_code\":0}");
    CHECK(missing.calls == 1 && missing.results == nil);
    CHECK(missing.error != nil && [missing.error containsString:@"缺少 trans_result"]);

    YuFullScreenTranslateFixtureParseCompletion *valid = RunParse(
        service, @"{\"error_code\":0,\"trans_result\":[{\"src\":\"a\",\"dst\":\"甲\"},{\"src\":1,\"dst\":\"bad\"},{\"src\":\"b\",\"dst\":2}]}");
    CHECK(valid.calls == 1 && valid.error == nil);
    CHECK(valid.results.count == 1);
    CHECK([valid.results[0][@"src"] isEqualToString:@"a"]);
    CHECK([valid.results[0][@"dst"] isEqualToString:@"甲"]);
}

int main(void) {
    @autoreleasepool {
        TestLongQuerySignatureCanonicalization();
        TestCanonicalSignatureFallbackDecision();
        TestTwoGroupsFirstSuccessSecondFailure();
        TestFirstFailure();
        TestOverlongAfterSuccess();
        TestOverlongFirstDoesNotSend();
        TestReversedAndDuplicateSources();
        TestBlankAndUnmatchedResults();
        TestParseInvalidJSONAndAPIErrors();
        printf("Production translation batching/matching native fixture: %u checks passed; mocked transport, no HTTP/OCR/capture.\n", checks);
    }
    return 0;
}
