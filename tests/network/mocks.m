// What a mock answers: addresses with "*" and ":name", several answers to one address told apart by what the
// request holds, and the network failing on purpose. Run with Saguru's agent and the mocks scripts/test-network.sh
// writes; the server named here does not exist, so anything not mocked fails.
#import <Foundation/Foundation.h>

static int failed;
static void Check(BOOL good, NSString *what) { printf("%s %s\n", good ? "bien" : "MAL ", what.UTF8String); if (!good) failed = 1; }
static NSInteger gStatus; static NSString *gBody; static NSError *gError;
static void Send(NSString *method, NSString *url, NSString *body, NSDictionary *headers) {
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    gStatus = 0; gBody = nil; gError = nil;
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:url]];
    request.HTTPMethod = method; request.timeoutInterval = 6;
    if (body) request.HTTPBody = [body dataUsingEncoding:NSUTF8StringEncoding];
    [headers enumerateKeysAndObjectsUsingBlock:^(id key, id value, BOOL *stop) { [request setValue:value forHTTPHeaderField:key]; }];
    [[NSURLSession.sharedSession dataTaskWithRequest:request completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        gStatus = [(NSHTTPURLResponse *)r statusCode]; gBody = d ? [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] : nil; gError = e;
        dispatch_semaphore_signal(done);
    }] resume];
    dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 20 * NSEC_PER_SEC));
}
#define H @"https://api.prueba.invalid"
#define GOT(text) (gStatus == 200 && [gBody isEqual:text])

int main(void) { @autoreleasepool {
    Send(@"GET", H @"/saldo", nil, nil);                         Check(GOT(@"exacto"), @"una dirección exacta");
    Send(@"GET", H @"/saldo?moneda=mxn", nil, nil);              Check(GOT(@"exacto"), @"la query no cuenta para la dirección");
    Send(@"GET", H @"/users/42", nil, nil);                      Check(GOT(@"usuario"), @":id vale por un tramo de la ruta");
    Send(@"GET", H @"/users/42/pedidos", nil, nil);              Check(gError != nil, @":id no vale por dos tramos: eso va a la red");
    Send(@"GET", H @"/catalogo/ropa/verano/7", nil, nil);        Check(GOT(@"catalogo"), @"* vale por lo que sea");
    Send(@"DELETE", H @"/sesion", nil, nil);                     Check(GOT(@"cualquiera"), @"un mock para cualquier método");
    Send(@"POST", H @"/saldo", nil, nil);                        Check(gError != nil, @"otro método que el del mock va a la red");
    Send(@"GET", @"https://otro.prueba.invalid/salud", nil, nil); Check(GOT(@"vivo"), @"una dirección que empieza por / vale para cualquier servidor");

    // Several answers to one address.
    Send(@"GET", H @"/plan?tipo=premium", nil, nil);             Check(GOT(@"plan premium"), @"respuesta según la query");
    Send(@"GET", H @"/plan?tipo=gratis", nil, nil);              Check(GOT(@"plan normal"), @"y la general para las demás");
    Send(@"POST", H @"/pago", @"{\"monto\":999999}", nil);       Check(gStatus == 402 && [gBody isEqual:@"sin saldo"], @"respuesta según el cuerpo");
    Send(@"POST", H @"/pago", @"{\"monto\":10}", nil);           Check(GOT(@"pagado"), @"y la general para los demás cuerpos");
    Send(@"GET", H @"/perfil", nil, @{@"X-Rol": @"admin"});      Check(GOT(@"perfil admin"), @"respuesta según una cabecera");
    Send(@"GET", H @"/perfil", nil, nil);                        Check(GOT(@"perfil"), @"y la general sin ella");

    // The answer a route gives when nothing says otherwise is the one marked as its own, wherever it is in the list.
    Send(@"GET", H @"/elegida", nil, nil);                       Check(GOT(@"segunda"), @"la respuesta de la ruta es la marcada, no la primera");

    // One after another.
    Send(@"GET", H @"/turnos", nil, nil);                        Check(GOT(@"uno"), @"una tras otra: la primera petición recibe la primera");
    Send(@"GET", H @"/turnos", nil, nil);                        Check(gStatus == 500 && [gBody isEqual:@"dos"], @"la segunda, la segunda");
    Send(@"GET", H @"/turnos", nil, nil);                        Check(GOT(@"tres"), @"la tercera, la tercera");
    Send(@"GET", H @"/turnos", nil, nil);                        Check(GOT(@"uno"), @"y vuelta a empezar");

    // The network failing.
    Send(@"GET", H @"/caido", nil, nil);                         Check(gError.code == NSURLErrorNotConnectedToInternet, [NSString stringWithFormat:@"sin conexión (%ld)", (long)gError.code]);
    Send(@"GET", H @"/lento", nil, nil);                         Check(gError.code == NSURLErrorTimedOut, [NSString stringWithFormat:@"tiempo agotado (%ld)", (long)gError.code]);
    Send(@"GET", H @"/cortado", nil, nil);                       Check(gError.code == NSURLErrorNetworkConnectionLost, [NSString stringWithFormat:@"conexión perdida (%ld)", (long)gError.code]);
    printf(failed ? "FALLA\n" : "OK\n");
} return failed; }
