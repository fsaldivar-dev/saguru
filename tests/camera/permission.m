// The camera's permission is Saguru's to say (see "Permission" in agent/SaguruCamera.m): this sets each state
// in the shared file's header, as Saguru's panel does, and checks the app is told so.
#import <AVFoundation/AVFoundation.h>
#import <sys/mman.h>
#import <fcntl.h>

static int failed;
static void Check(BOOL good, const char *what) { printf("%s %s\n", good ? "bien" : "MAL ", what); if (!good) failed = 1; }

int main(void) { @autoreleasepool {
    NSString *path = [@(getenv("SAGURU_CAM_FOLDER")) stringByAppendingPathComponent:@"frame.bgra"];
    int file = open(path.fileSystemRepresentation, O_RDWR);
    uint32_t *header = mmap(NULL, 64, PROT_READ | PROT_WRITE, MAP_SHARED, file, 0);
    if (file < 0 || header == MAP_FAILED) { printf("no se pudo abrir %s\n", path.UTF8String); return 2; }
    AVCaptureDevice *camera = [AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeVideo];
    NSError *error;

    header[5] = 0;
    Check([AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeVideo] == AVAuthorizationStatusAuthorized, "permitida: el estado es autorizado");
    Check([AVCaptureDeviceInput deviceInputWithDevice:camera error:&error] != nil, "permitida: se puede abrir la cámara");

    header[5] = 2;
    Check([AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeVideo] == AVAuthorizationStatusDenied, "denegada: el estado es denegado");
    Check([AVCaptureDeviceInput deviceInputWithDevice:camera error:&error] == nil && error.code == AVErrorApplicationIsNotAuthorizedToUseDevice, "denegada: abrir la cámara falla con el error de permiso");
    error = nil;
    Check([[AVCaptureDeviceInput alloc] initWithDevice:camera error:&error] == nil && error.code == AVErrorApplicationIsNotAuthorizedToUseDevice, "denegada: también con init");
    dispatch_semaphore_t done = dispatch_semaphore_create(0); __block BOOL granted = YES;
    [AVCaptureDevice requestAccessForMediaType:AVMediaTypeVideo completionHandler:^(BOOL g) { granted = g; dispatch_semaphore_signal(done); }];
    // The answer comes by way of the main queue, which this test has to keep turning.
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:3];
    while (dispatch_semaphore_wait(done, DISPATCH_TIME_NOW) && until.timeIntervalSinceNow > 0) [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    Check(!granted, "denegada: pedir el permiso contesta que no");

    header[5] = 1; header[6] = 7;
    Check([AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeVideo] == AVAuthorizationStatusNotDetermined, "preguntar: el estado es sin decidir");

    header[5] = 0;
    Check([AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeVideo] == AVAuthorizationStatusAuthorized, "de vuelta a permitida, sin relanzar");
    printf(failed ? "FALLA\n" : "OK\n");
} return failed; }
