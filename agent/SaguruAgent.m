// SaguruAgent: loaded into an app running in the iOS Simulator (never part of the app itself).
// It watches the app's URLSession traffic and can answer chosen requests with a saved response.
//
// It talks to Saguru through a folder on the Mac, which the simulator shares:
//   events.jsonl   one JSON object per line, written here: a request starting, a request ending
//   <id>.req/.res  the bodies, as files, so images and other binaries travel untouched
//   mocks.json     written by Saguru: the responses to give instead of going to the network
#import <Foundation/Foundation.h>
#import <objc/runtime.h>

static NSString *gFolder;
static dispatch_queue_t gWriter;
static NSString *const kHandled = @"dev.saguru.handled";
static const NSUInteger kStoredBodyLimit = 8 * 1024 * 1024;

static void Emit(NSDictionary *event) {
    NSData *json = [NSJSONSerialization dataWithJSONObject:event options:0 error:nil];
    if (!json) return;
    dispatch_async(gWriter, ^{
        NSString *path = [gFolder stringByAppendingPathComponent:@"events.jsonl"];
        if (![NSFileManager.defaultManager fileExistsAtPath:path]) [NSFileManager.defaultManager createFileAtPath:path contents:nil attributes:nil];
        NSFileHandle *handle = [NSFileHandle fileHandleForWritingAtPath:path];
        [handle seekToEndOfFile];
        [handle writeData:json];
        [handle writeData:[@"\n" dataUsingEncoding:NSUTF8StringEncoding]];
        [handle closeFile];
    });
}

static NSString *SaveBody(NSData *data, NSString *identifier, NSString *suffix) {
    if (data.length == 0) return nil;
    NSString *path = [gFolder stringByAppendingPathComponent:[NSString stringWithFormat:@"%@.%@", identifier, suffix]];
    NSData *stored = data.length > kStoredBodyLimit ? [data subdataWithRange:NSMakeRange(0, kStoredBodyLimit)] : data;
    return [stored writeToFile:path atomically:YES] ? path : nil;
}

/// The URL without its query: what a mock is matched against.
static NSString *Route(NSURL *url) {
    NSURLComponents *parts = [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];
    parts.query = nil;
    parts.fragment = nil;
    return parts.string ?: url.absoluteString;
}

/// A mock's address as a pattern: "*" stands for anything, and ":name" for one piece of the path, so
/// "https://api.example.com/users/:id" answers for every user. One that starts with "/" is for any server.
static NSRegularExpression *Pattern(NSString *address) {
    NSMutableString *regex = [NSMutableString stringWithString:@"^"];
    if ([address hasPrefix:@"/"]) [regex appendString:@"[A-Za-z][A-Za-z0-9+.-]*://[^/]+"];
    NSUInteger length = address.length;
    for (NSUInteger i = 0; i < length; i++) {
        unichar c = [address characterAtIndex:i];
        if (c == '*') { [regex appendString:@".*"]; continue; }
        if (c == ':' && i > 0 && [address characterAtIndex:i - 1] == '/' && i + 1 < length && [NSCharacterSet.letterCharacterSet characterIsMember:[address characterAtIndex:i + 1]]) {
            while (i + 1 < length && ([NSCharacterSet.alphanumericCharacterSet characterIsMember:[address characterAtIndex:i + 1]] || [address characterAtIndex:i + 1] == '_')) i++;
            [regex appendString:@"[^/]+"];
            continue;
        }
        [regex appendString:[NSRegularExpression escapedPatternForString:[NSString stringWithCharacters:&c length:1]]];
    }
    [regex appendString:@"$"];
    return [NSRegularExpression regularExpressionWithPattern:regex options:0 error:nil];
}

/// Whether a mock that only answers some requests answers this one: those whose query, headers or body hold a text.
static BOOL Holds(NSDictionary *mock, NSURLRequest *request, NSData *body) {
    NSString *where = mock[@"whenIn"], *text = mock[@"whenContains"];
    if (![where isKindOfClass:NSString.class] || where.length == 0 || ![text isKindOfClass:NSString.class] || text.length == 0) return YES;
    NSString *hay = @"";
    if ([where isEqualToString:@"query"]) hay = request.URL.query.stringByRemovingPercentEncoding ?: request.URL.query ?: @"";
    else if ([where isEqualToString:@"header"]) {
        NSMutableString *lines = [NSMutableString string];
        [request.allHTTPHeaderFields enumerateKeysAndObjectsUsingBlock:^(NSString *key, NSString *value, BOOL *stop) { [lines appendFormat:@"%@: %@\n", key, value]; }];
        hay = lines;
    } else if ([where isEqualToString:@"body"]) hay = [[NSString alloc] initWithData:body ?: [NSData data] encoding:NSUTF8StringEncoding] ?: @"";
    return [hay rangeOfString:text options:NSCaseInsensitiveSearch].location != NSNotFound;
}

/// The answer for a request, if Saguru has a mock for it. The first mock of the list that fits the request's
/// method and address is the one (Saguru puts exact addresses first); which of its answers is given depends on
/// the mock: one after another on each request, one at random, or else the first whose rule the request meets
/// and, when none does, the one marked as the mock's own. The file is read again whenever it changes.
static NSDictionary *MockFor(NSURLRequest *request, NSData *body) {
    static NSArray *mocks;
    static NSArray *patterns;
    static NSDate *loaded;
    static NSMutableDictionary *turns;
    static NSObject *lock;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ lock = [NSObject new]; turns = [NSMutableDictionary dictionary]; });
    @synchronized (lock) {
        NSString *path = [gFolder stringByAppendingPathComponent:@"mocks.json"];
        NSDate *modified = [NSFileManager.defaultManager attributesOfItemAtPath:path error:nil][NSFileModificationDate];
        if (modified && ![modified isEqualToDate:loaded]) {
            NSData *data = [NSData dataWithContentsOfFile:path];
            id parsed = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
            mocks = [parsed isKindOfClass:NSArray.class] ? parsed : @[];
            NSMutableArray *made = [NSMutableArray array];
            for (NSDictionary *mock in mocks) [made addObject:Pattern([mock[@"url"] isKindOfClass:NSString.class] ? mock[@"url"] : @"") ?: (id)NSNull.null];
            patterns = made;
            loaded = modified;
        }
        NSString *method = request.HTTPMethod.uppercaseString ?: @"GET";
        NSString *route = Route(request.URL);
        for (NSUInteger i = 0; i < mocks.count; i++) {
            NSDictionary *mock = mocks[i];
            if (![mock isKindOfClass:NSDictionary.class]) continue;
            if (![mock[@"method"] isEqual:method] && ![mock[@"method"] isEqual:@"ANY"]) continue;
            NSRegularExpression *pattern = patterns[i];
            if ((id)pattern == NSNull.null || [pattern numberOfMatchesInString:route options:0 range:NSMakeRange(0, route.length)] == 0) continue;
            NSArray *answers = [mock[@"responses"] isKindOfClass:NSArray.class] ? mock[@"responses"] : nil;
            if (answers.count == 0) continue;
            NSString *mode = [mock[@"mode"] isKindOfClass:NSString.class] ? mock[@"mode"] : @"";
            if ([mode isEqualToString:@"sequence"]) {
                NSString *key = [mock[@"id"] isKindOfClass:NSString.class] ? mock[@"id"] : [NSString stringWithFormat:@"%lu", (unsigned long)i];
                NSUInteger turn = [turns[key] unsignedIntegerValue];
                turns[key] = @(turn + 1);
                return answers[turn % answers.count];
            }
            if ([mode isEqualToString:@"random"]) return answers[arc4random_uniform((uint32_t)answers.count)];
            for (NSDictionary *answer in answers) {
                NSString *where = answer[@"whenIn"];
                if ([where isKindOfClass:NSString.class] && where.length && Holds(answer, request, body)) return answer;
            }
            NSUInteger own = [mock[@"default"] unsignedIntegerValue];
            return answers[own < answers.count ? own : 0];
        }
        return nil;
    }
}

@interface SaguruURLProtocol : NSURLProtocol
- (void)carried:(NSURLSessionTask *)task response:(NSURLResponse *)response;
- (void)carried:(NSURLSessionTask *)task data:(NSData *)data;
- (void)carried:(NSURLSessionTask *)task metrics:(NSURLSessionTaskMetrics *)metrics;
- (void)carried:(NSURLSessionTask *)task finished:(NSError *)error;
- (void)carried:(NSURLSessionTask *)task redirected:(NSHTTPURLResponse *)response to:(NSURLRequest *)request
     completion:(void (^)(NSURLRequest *))completion;
- (void)carried:(NSURLSessionTask *)task challenge:(NSURLAuthenticationChallenge *)challenge
     completion:(void (^)(NSURLSessionAuthChallengeDisposition, NSURLCredential *))completion;
@end

// MARK: Carrying the real request

// The app's request is carried by a session of the agent's, and the point of the agent is to watch without
// changing anything. So that session is set up like the app's own (its timeouts, cookies, headers), one is kept
// for each session of the app so connections are reused as they would be, and whatever the network asks along
// the way (whether to trust the server, a password, whether to follow a redirect) is passed on for the app to
// answer, as it would be without the agent.

/// The answer to a question passed on to the app comes back through this.
@interface SaguruSender : NSObject <NSURLAuthenticationChallengeSender>
@property (copy) void (^completion)(NSURLSessionAuthChallengeDisposition, NSURLCredential *);
- (void)answer:(NSURLSessionAuthChallengeDisposition)disposition with:(NSURLCredential *)credential;
@end
@implementation SaguruSender
- (void)answer:(NSURLSessionAuthChallengeDisposition)disposition with:(NSURLCredential *)credential {
    void (^completion)(NSURLSessionAuthChallengeDisposition, NSURLCredential *);
    @synchronized (self) { completion = self.completion; self.completion = nil; }
    if (completion) completion(disposition, credential);
}
- (void)useCredential:(NSURLCredential *)credential forAuthenticationChallenge:(NSURLAuthenticationChallenge *)challenge { [self answer:NSURLSessionAuthChallengeUseCredential with:credential]; }
- (void)continueWithoutCredentialForAuthenticationChallenge:(NSURLAuthenticationChallenge *)challenge { [self answer:NSURLSessionAuthChallengeUseCredential with:nil]; }
- (void)cancelAuthenticationChallenge:(NSURLAuthenticationChallenge *)challenge { [self answer:NSURLSessionAuthChallengeCancelAuthenticationChallenge with:nil]; }
- (void)performDefaultHandlingForAuthenticationChallenge:(NSURLAuthenticationChallenge *)challenge { [self answer:NSURLSessionAuthChallengePerformDefaultHandling with:nil]; }
- (void)rejectProtectionSpaceAndContinueWithChallenge:(NSURLAuthenticationChallenge *)challenge { [self answer:NSURLSessionAuthChallengeRejectProtectionSpace with:nil]; }
// Dropped without an answer: the request must not hang on it.
- (void)dealloc { if (_completion) _completion(NSURLSessionAuthChallengePerformDefaultHandling, nil); }
@end

/// The one delegate of every carrying session: it hands each event to the request it belongs to.
@interface SaguruCarrier : NSObject <NSURLSessionDataDelegate>
@end
@implementation SaguruCarrier {
    NSMapTable<NSURLSessionTask *, SaguruURLProtocol *> *_owners;
}
+ (instancetype)shared { static SaguruCarrier *carrier; static dispatch_once_t once; dispatch_once(&once, ^{ carrier = [SaguruCarrier new]; }); return carrier; }
- (instancetype)init { if ((self = [super init])) _owners = [NSMapTable weakToWeakObjectsMapTable]; return self; }
- (void)task:(NSURLSessionTask *)task belongsTo:(SaguruURLProtocol *)owner { @synchronized (self) { [_owners setObject:owner forKey:task]; } }
- (void)forget:(NSURLSessionTask *)task { if (task) @synchronized (self) { [_owners removeObjectForKey:task]; } }
- (SaguruURLProtocol *)owner:(NSURLSessionTask *)task { @synchronized (self) { return [_owners objectForKey:task]; } }

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task didReceiveResponse:(NSURLResponse *)response
 completionHandler:(void (^)(NSURLSessionResponseDisposition))completionHandler {
    [[self owner:task] carried:task response:response];
    completionHandler(NSURLSessionResponseAllow);
}
- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task didReceiveData:(NSData *)data { [[self owner:task] carried:task data:data]; }
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didFinishCollectingMetrics:(NSURLSessionTaskMetrics *)metrics { [[self owner:task] carried:task metrics:metrics]; }
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    [[self owner:task] carried:task finished:error];
    [self forget:task];
}
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task willPerformHTTPRedirection:(NSHTTPURLResponse *)response
        newRequest:(NSURLRequest *)request completionHandler:(void (^)(NSURLRequest *))completionHandler {
    SaguruURLProtocol *owner = [self owner:task];
    if (!owner) { completionHandler(request); return; }
    [owner carried:task redirected:response to:request completion:completionHandler];
}
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didReceiveChallenge:(NSURLAuthenticationChallenge *)challenge
 completionHandler:(void (^)(NSURLSessionAuthChallengeDisposition, NSURLCredential *))completionHandler {
    SaguruURLProtocol *owner = [self owner:task];
    if (owner) [owner carried:task challenge:challenge completion:completionHandler];
    else completionHandler(NSURLSessionAuthChallengePerformDefaultHandling, nil);
}
@end

/// Ends the carrying session when the app's session it was made for goes away.
@interface SaguruCarried : NSObject
@property NSURLSession *session;
@end
@implementation SaguruCarried
- (void)dealloc { [_session finishTasksAndInvalidate]; }
@end

static NSURLSession *Carrying(NSURLSessionConfiguration *like) {
    NSURLSessionConfiguration *configuration = [like copy] ?: NSURLSessionConfiguration.defaultSessionConfiguration;
    NSMutableArray *classes = [configuration.protocolClasses mutableCopy] ?: [NSMutableArray array];
    [classes removeObject:NSClassFromString(@"SaguruURLProtocol")];
    configuration.protocolClasses = classes;
    return [NSURLSession sessionWithConfiguration:configuration delegate:SaguruCarrier.shared delegateQueue:nil];
}

/// The app's session a task of the app's is in. A task does not say so in public, so this may come back empty.
static NSURLSession *SessionOf(NSURLSessionTask *task) {
    NSURLSession *origin;
    @try { if ([task respondsToSelector:NSSelectorFromString(@"session")]) origin = [task valueForKey:@"session"]; } @catch (id) {}
    return [origin isKindOfClass:NSURLSession.class] ? origin : nil;
}

/// The session that carries the requests of the app's session `task` belongs to; when that is not known, one
/// session carries the lot.
static NSURLSession *CarryingSessionFor(NSURLSessionTask *task) {
    static char kCarried;
    static NSURLSession *fallback;
    static NSObject *lock;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ lock = [NSObject new]; });
    NSURLSession *origin = SessionOf(task);
    @synchronized (lock) {
        if (!origin) {
            if (!fallback) fallback = Carrying(nil);
            return fallback;
        }
        SaguruCarried *carried = objc_getAssociatedObject(origin, &kCarried);
        if (!carried) {
            carried = [SaguruCarried new];
            carried.session = Carrying(origin.configuration);
            objc_setAssociatedObject(origin, &kCarried, carried, OBJC_ASSOCIATION_RETAIN);
        }
        return carried.session;
    }
}

@implementation SaguruURLProtocol {
    NSURLSessionTask *_carrying;
    BOOL _ended, _reported;
    NSString *_identifier;
    NSDate *_started;
    NSMutableData *_received;
    NSUInteger _receivedLength;
    NSHTTPURLResponse *_response;
    NSDictionary *_sent;
    NSString *_protocol;
    BOOL _stopped;
}

+ (BOOL)canInitWithRequest:(NSURLRequest *)request {
    NSString *scheme = request.URL.scheme.lowercaseString;
    if (![scheme isEqualToString:@"http"] && ![scheme isEqualToString:@"https"]) return NO;
    // A request this agent is already carrying must go to the network, not back in here.
    return [NSURLProtocol propertyForKey:kHandled inRequest:request] == nil;
}

+ (BOOL)canInitWithTask:(NSURLSessionTask *)task {
    // Only plain data-style tasks: streams and web sockets are left alone.
    if ([task isKindOfClass:NSClassFromString(@"NSURLSessionStreamTask")] || [task isKindOfClass:NSClassFromString(@"NSURLSessionWebSocketTask")]) return NO;
    return task.currentRequest ? [self canInitWithRequest:task.currentRequest] : NO;
}

+ (NSURLRequest *)canonicalRequestForRequest:(NSURLRequest *)request { return request; }

- (void)startLoading {
    _identifier = NSUUID.UUID.UUIDString;
    _started = [NSDate date];
    _received = [NSMutableData data];

    NSMutableURLRequest *request = [self.request mutableCopy];
    [NSURLProtocol setProperty:@YES forKey:kHandled inRequest:request];
    // URLSession hands the body over as a stream; it has to be read here to be seen, and put back to be sent.
    NSData *body = request.HTTPBody;
    if (!body && request.HTTPBodyStream) {
        NSInputStream *stream = request.HTTPBodyStream;
        NSMutableData *read = [NSMutableData data];
        [stream open];
        uint8_t buffer[16384];
        NSInteger count;
        while ((count = [stream read:buffer maxLength:sizeof(buffer)]) > 0) [read appendBytes:buffer length:(NSUInteger)count];
        [stream close];
        body = read;
        request.HTTPBody = read;
    }

    NSMutableDictionary *start = [@{
        @"phase": @"start", @"id": _identifier, @"method": request.HTTPMethod ?: @"GET", @"url": request.URL.absoluteString ?: @"",
        @"headers": request.allHTTPHeaderFields ?: @{}, @"size": @(body.length), @"time": @(_started.timeIntervalSince1970),
    } mutableCopy];
    NSString *saved = SaveBody(body, _identifier, @"req");
    if (saved) start[@"body"] = saved;
    Emit(start);

    NSDictionary *mock = MockFor(request, body);
    if (mock) {
        double delay = [mock[@"delay"] doubleValue] / 1000.0;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            [self answerWithMock:mock];
        });
        return;
    }
    NSURLSessionTask *carrying = [CarryingSessionFor(self.task) dataTaskWithRequest:request];
    @synchronized (self) { _carrying = carrying; }
    [SaguruCarrier.shared task:carrying belongsTo:self];
    [carrying resume];
}

- (void)answerWithMock:(NSDictionary *)mock {
    @synchronized (self) { if (_stopped) return; }
    // A mock can also be the network failing: no connection, no answer in time, the connection dropped.
    NSString *fault = [mock[@"fault"] isKindOfClass:NSString.class] ? mock[@"fault"] : @"";
    if (fault.length) {
        NSInteger code = [fault isEqualToString:@"offline"] ? NSURLErrorNotConnectedToInternet
            : [fault isEqualToString:@"timeout"] ? NSURLErrorTimedOut : NSURLErrorNetworkConnectionLost;
        NSError *error = [NSError errorWithDomain:NSURLErrorDomain code:code userInfo:@{NSURLErrorFailingURLErrorKey: self.request.URL ?: [NSURL URLWithString:@"about:blank"]}];
        [self.client URLProtocol:self didFailWithError:error];
        [self reportEnd:error mocked:YES];
        return;
    }
    NSData *body = mock[@"body"] ? [NSData dataWithContentsOfFile:mock[@"body"]] : nil;
    NSDictionary *headers = [mock[@"headers"] isKindOfClass:NSDictionary.class] ? mock[@"headers"] : @{};
    NSHTTPURLResponse *response = [[NSHTTPURLResponse alloc] initWithURL:self.request.URL statusCode:[mock[@"status"] integerValue]
                                                             HTTPVersion:@"HTTP/1.1" headerFields:headers];
    [self.client URLProtocol:self didReceiveResponse:response cacheStoragePolicy:NSURLCacheStorageNotAllowed];
    if (body.length) [self.client URLProtocol:self didLoadData:body];
    [self.client URLProtocolDidFinishLoading:self];
    _response = response;
    _receivedLength = body.length;
    [_received setData:body ?: [NSData data]];
    [self reportEnd:nil mocked:YES];
}

- (void)stopLoading {
    NSURLSessionTask *carrying;
    @synchronized (self) { _stopped = YES; carrying = _carrying; _carrying = nil; }
    [SaguruCarrier.shared forget:carrying];
    [carrying cancel];
}

- (void)reportEnd:(NSError *)error mocked:(BOOL)mocked {
    @synchronized (self) { if (_reported) return; _reported = YES; }
    NSMutableDictionary *end = [@{
        @"phase": @"end", @"id": _identifier, @"duration": @(-_started.timeIntervalSinceNow), @"size": @(_receivedLength), @"mocked": @(mocked),
    } mutableCopy];
    if (_response) {
        end[@"status"] = @(_response.statusCode);
        NSMutableDictionary *headers = [NSMutableDictionary dictionary];
        [_response.allHeaderFields enumerateKeysAndObjectsUsingBlock:^(id key, id value, BOOL *stop) { headers[[key description]] = [value description]; }];
        end[@"headers"] = headers;
        if (_response.MIMEType) end[@"mime"] = _response.MIMEType;
    }
    // The headers that really went out: the app's own plus the ones the system adds (User-Agent, Accept…).
    if (_sent.count) end[@"sent"] = _sent;
    if (_protocol) end[@"protocol"] = _protocol;
    if (error) end[@"error"] = error.localizedDescription ?: @"Error";
    NSString *saved = SaveBody(_received, _identifier, @"res");
    if (saved) end[@"body"] = saved;
    Emit(end);
}

// MARK: The real request, carried on the app's behalf

/// Whether this request still wants to hear about `task`: not once the app has stopped it, or it has ended.
- (BOOL)listening:(NSURLSessionTask *)task { @synchronized (self) { return !_stopped && !_ended && task == _carrying; } }

- (void)carried:(NSURLSessionTask *)task response:(NSURLResponse *)response {
    if (![self listening:task]) return;
    if ([response isKindOfClass:NSHTTPURLResponse.class]) _response = (NSHTTPURLResponse *)response;
    [self.client URLProtocol:self didReceiveResponse:response cacheStoragePolicy:NSURLCacheStorageNotAllowed];
}

- (void)carried:(NSURLSessionTask *)task data:(NSData *)data {
    if (![self listening:task]) return;
    [self.client URLProtocol:self didLoadData:data];
    _receivedLength += data.length;
    if (_received.length < kStoredBodyLimit) [_received appendData:data];
}

- (void)carried:(NSURLSessionTask *)task metrics:(NSURLSessionTaskMetrics *)metrics {
    _sent = metrics.transactionMetrics.lastObject.request.allHTTPHeaderFields;
    _protocol = metrics.transactionMetrics.lastObject.networkProtocolName;
}

- (void)carried:(NSURLSessionTask *)task finished:(NSError *)error {
    @synchronized (self) { if (_ended || task != _carrying) return; _ended = YES; }
    BOOL stopped; @synchronized (self) { stopped = _stopped; }
    if (!stopped) {
        if (error) [self.client URLProtocol:self didFailWithError:error];
        else [self.client URLProtocolDidFinishLoading:self];
    }
    // A cancelled request was cancelled by the app itself; it is still worth showing.
    [self reportEnd:error mocked:NO];
}

/// A redirect is the app's to decide, and it is told of it the way the system tells it. If it follows, the
/// system stops this request and makes the new one, which Saguru shows next; if it does not, it is waiting for
/// the 3xx itself as the answer. Nothing says which, so the 3xx is held back a moment to see whether the stop comes.
- (void)carried:(NSURLSessionTask *)task redirected:(NSHTTPURLResponse *)response to:(NSURLRequest *)request
     completion:(void (^)(NSURLRequest *))completion {
    if (![self listening:task]) { completion(nil); return; }
    _response = response;
    NSMutableURLRequest *next = [request mutableCopy];
    [NSURLProtocol removePropertyForKey:kHandled inRequest:next];
    [self.client URLProtocol:self wasRedirectedToRequest:next redirectResponse:response];
    [self reportEnd:nil mocked:NO];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        // Not following it here makes the 3xx arrive as this request's answer, for an app that did not follow.
        completion(nil);
    });
}

/// Whether to trust the server, a client certificate, a password: asked of the app's own session delegate, with
/// the app's own task, exactly as the system would. (Handing the question to the URL loading system instead gets
/// the app asked but, for passwords, never brings its answer back.)
- (void)carried:(NSURLSessionTask *)task challenge:(NSURLAuthenticationChallenge *)challenge
     completion:(void (^)(NSURLSessionAuthChallengeDisposition, NSURLCredential *))completion {
    if (![self listening:task]) { completion(NSURLSessionAuthChallengeCancelAuthenticationChallenge, nil); return; }
    NSURLSessionTask *mine = self.task;
    NSURLSession *session = SessionOf(mine);
    if (!session) {
        // An app's request that came some other way (NSURLConnection): only the system can pass it on, and
        // that works for trusting a server; anything else gets what the system does by default.
        if (![challenge.protectionSpace.authenticationMethod isEqualToString:NSURLAuthenticationMethodServerTrust]) { completion(NSURLSessionAuthChallengePerformDefaultHandling, nil); return; }
        SaguruSender *sender = [SaguruSender new];
        sender.completion = completion;
        [self.client URLProtocol:self didReceiveAuthenticationChallenge:[[NSURLAuthenticationChallenge alloc] initWithAuthenticationChallenge:challenge sender:sender]];
        return;
    }
    SaguruSender *once = [SaguruSender new];   // answers once, and by default if the app never does
    once.completion = completion;
    void (^answer)(NSURLSessionAuthChallengeDisposition, NSURLCredential *) = ^(NSURLSessionAuthChallengeDisposition disposition, NSURLCredential *credential) { [once answer:disposition with:credential]; };
    NSString *method = challenge.protectionSpace.authenticationMethod;
    BOOL connection = [@[NSURLAuthenticationMethodServerTrust, NSURLAuthenticationMethodClientCertificate, NSURLAuthenticationMethodNTLM, NSURLAuthenticationMethodNegotiate] containsObject:method];
    id<NSURLSessionTaskDelegate> ofSession = (id)session.delegate, ofTask = nil;
    if (@available(iOS 15.0, *)) ofTask = mine.delegate;
    SEL forTask = @selector(URLSession:task:didReceiveChallenge:completionHandler:), forSession = @selector(URLSession:didReceiveChallenge:completionHandler:);
    void (^ask)(void);
    if (connection && [ofSession respondsToSelector:forSession]) ask = ^{ [(id<NSURLSessionDelegate>)ofSession URLSession:session didReceiveChallenge:challenge completionHandler:answer]; };
    else if ([ofTask respondsToSelector:forTask]) ask = ^{ [ofTask URLSession:session task:mine didReceiveChallenge:challenge completionHandler:answer]; };
    else if ([ofSession respondsToSelector:forTask]) ask = ^{ [ofSession URLSession:session task:mine didReceiveChallenge:challenge completionHandler:answer]; };
    else { answer(NSURLSessionAuthChallengePerformDefaultHandling, nil); return; }
    [session.delegateQueue addOperationWithBlock:ask];
}

@end

// MARK: Installing

static void Include(NSURLSessionConfiguration *configuration) {
    NSMutableArray *classes = [configuration.protocolClasses mutableCopy] ?: [NSMutableArray array];
    if (![classes containsObject:SaguruURLProtocol.class]) {
        [classes insertObject:SaguruURLProtocol.class atIndex:0];
        configuration.protocolClasses = classes;
    }
}

static NSURLSessionConfiguration *(*gDefault)(id, SEL);
static NSURLSessionConfiguration *(*gEphemeral)(id, SEL);
static NSURLSessionConfiguration *DefaultConfiguration(id self, SEL _cmd) { NSURLSessionConfiguration *c = gDefault(self, _cmd); Include(c); return c; }
static NSURLSessionConfiguration *EphemeralConfiguration(id self, SEL _cmd) { NSURLSessionConfiguration *c = gEphemeral(self, _cmd); Include(c); return c; }

__attribute__((constructor)) static void SaguruAgentLoad(void) {
    const char *folder = getenv("SAGURU_NET_FOLDER");
    if (!folder) return;
    gFolder = [NSString stringWithUTF8String:folder];
    gWriter = dispatch_queue_create("dev.saguru.agent", DISPATCH_QUEUE_SERIAL);
    // URLSession.shared and anything using the registered protocols.
    [NSURLProtocol registerClass:SaguruURLProtocol.class];
    // Sessions created with their own configuration: the configuration is handed out with this agent in it.
    Class meta = object_getClass(NSURLSessionConfiguration.class);
    Method method = class_getInstanceMethod(meta, @selector(defaultSessionConfiguration));
    gDefault = (void *)method_setImplementation(method, (IMP)DefaultConfiguration);
    method = class_getInstanceMethod(meta, @selector(ephemeralSessionConfiguration));
    gEphemeral = (void *)method_setImplementation(method, (IMP)EphemeralConfiguration);
    Emit(@{@"phase": @"hello", @"app": NSBundle.mainBundle.bundleIdentifier ?: @"", @"time": @(NSDate.date.timeIntervalSince1970)});
}
