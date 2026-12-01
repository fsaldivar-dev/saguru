// With Saguru's agent watching the network, an app must still be asked what it is asked without it: whether to
// trust a server, whether to follow a redirect, and for a password. Run against tests/network/server.py.
//   fidelity <port>
#import <Foundation/Foundation.h>

static int failed;
static void Check(BOOL good, NSString *what) { printf("%s %s\n", good ? "bien" : "MAL ", what.UTF8String); if (!good) failed = 1; }

@interface Asked : NSObject <NSURLSessionTaskDelegate>
@property BOOL trust, follow, password;      // what to answer
@property int askedTrust, askedRedirect, askedPassword;
@end
@implementation Asked
- (void)URLSession:(NSURLSession *)s task:(NSURLSessionTask *)t didReceiveChallenge:(NSURLAuthenticationChallenge *)c completionHandler:(void (^)(NSURLSessionAuthChallengeDisposition, NSURLCredential *))done {
    NSString *method = c.protectionSpace.authenticationMethod;
    if ([method isEqual:NSURLAuthenticationMethodServerTrust]) {
        self.askedTrust++;
        if (self.trust) done(NSURLSessionAuthChallengeUseCredential, [NSURLCredential credentialForTrust:c.protectionSpace.serverTrust]);
        else done(NSURLSessionAuthChallengeCancelAuthenticationChallenge, nil);
    } else if ([method isEqual:NSURLAuthenticationMethodHTTPBasic]) {
        self.askedPassword++;
        if (self.password && c.previousFailureCount == 0) done(NSURLSessionAuthChallengeUseCredential, [NSURLCredential credentialWithUser:@"user" password:@"pass" persistence:NSURLCredentialPersistenceNone]);
        else done(NSURLSessionAuthChallengeCancelAuthenticationChallenge, nil);
    } else done(NSURLSessionAuthChallengePerformDefaultHandling, nil);
}
- (void)URLSession:(NSURLSession *)s task:(NSURLSessionTask *)t willPerformHTTPRedirection:(NSHTTPURLResponse *)r newRequest:(NSURLRequest *)request completionHandler:(void (^)(NSURLRequest *))done {
    self.askedRedirect++;
    done(self.follow ? request : nil);
}
@end

typedef struct { NSInteger status; __unsafe_unretained NSString *body; __unsafe_unretained NSError *error; } Got;
static NSInteger gStatus; static NSString *gBody; static NSError *gError;
static void Get(NSURLSession *session, NSString *url) {
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    gStatus = 0; gBody = nil; gError = nil;
    [[session dataTaskWithURL:[NSURL URLWithString:url] completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        gStatus = [(NSHTTPURLResponse *)r statusCode]; gBody = d ? [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] : nil; gError = e;
        dispatch_semaphore_signal(done);
    }] resume];
    if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 15 * NSEC_PER_SEC))) { gError = [NSError errorWithDomain:@"test" code:1 userInfo:@{NSLocalizedDescriptionKey: @"sin respuesta en 15 s"}]; }
}
static NSURLSession *Session(Asked *asked, BOOL ephemeral) {
    NSURLSessionConfiguration *c = ephemeral ? NSURLSessionConfiguration.ephemeralSessionConfiguration : NSURLSessionConfiguration.defaultSessionConfiguration;
    c.requestCachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
    return [NSURLSession sessionWithConfiguration:c delegate:asked delegateQueue:nil];
}

int main(int argc, char **argv) { @autoreleasepool {
    NSString *base = [NSString stringWithFormat:@"https://127.0.0.1:%s", argv[1]];
    #define URL(path) [base stringByAppendingString:path]

    Asked *a = [Asked new]; a.trust = NO;
    Get(Session(a, YES), URL(@"/plain"));
    Check(a.askedTrust > 0, @"servidor sin confianza: se le pregunta a la app");
    Check(gError != nil, @"servidor sin confianza, la app dice que no: la petición falla");

    a = [Asked new]; a.trust = YES;
    Get(Session(a, YES), URL(@"/plain"));
    Check(gStatus == 200 && [gBody isEqual:@"hello"], [NSString stringWithFormat:@"servidor sin confianza, la app dice que sí: llega la respuesta (%ld %@)", (long)gStatus, gError.localizedDescription ?: @""]);

    a = [Asked new]; a.trust = YES; a.follow = NO;
    Get(Session(a, YES), URL(@"/redirect"));
    Check(a.askedRedirect == 1, [NSString stringWithFormat:@"redirección: se le pregunta a la app (%d)", a.askedRedirect]);
    Check(gStatus == 302, [NSString stringWithFormat:@"redirección que la app no sigue: recibe el 302 (%ld %@)", (long)gStatus, gError.localizedDescription ?: @""]);

    a = [Asked new]; a.trust = YES; a.follow = YES;
    Get(Session(a, YES), URL(@"/redirect"));
    Check(gStatus == 200 && [gBody isEqual:@"hello"], [NSString stringWithFormat:@"redirección que la app sigue: llega al destino (%ld)", (long)gStatus]);

    a = [Asked new]; a.trust = YES; a.password = YES;
    Get(Session(a, YES), URL(@"/auth"));
    Check(a.askedPassword > 0, @"contraseña: se le pregunta a la app");
    Check(gStatus == 200 && [gBody isEqual:@"secret"], [NSString stringWithFormat:@"contraseña correcta: llega la respuesta (%ld %@)", (long)gStatus, gError.localizedDescription ?: @""]);

    a = [Asked new]; a.trust = YES; a.password = NO;
    Get(Session(a, YES), URL(@"/auth"));
    Check(gStatus != 200, [NSString stringWithFormat:@"sin contraseña: no pasa (%ld)", (long)gStatus]);

    // A session that keeps nothing must not leave its cookies where the next one finds them.
    a = [Asked new]; a.trust = YES;
    NSURLSession *one = Session(a, YES);
    Get(one, URL(@"/cookie")); Get(one, URL(@"/cookie/echo"));
    Check([gBody containsString:@"taste=mint"], [NSString stringWithFormat:@"cookies: la misma sesión las devuelve (%@)", gBody]);
    Get(Session(a, YES), URL(@"/cookie/echo"));
    Check([gBody isEqual:@"none"], [NSString stringWithFormat:@"cookies: otra sesión efímera no las ve (%@)", gBody]);

    printf(failed ? "FALLA\n" : "OK\n");
} return failed; }
