#import <Foundation/Foundation.h>
#import <CommonCrypto/CommonDigest.h>
#import <os/log.h>

static NSString * const kLogSubsystem = @"com.tencent.qy1.aioutfit.ModelBootstrap";

static NSDictionary<NSString *, NSString *> *ModelHashes(void) {
    return @{
        @"scrfd-10g.bf16.safetensors": @"68378366eb98af35ea2103143c0736854f70ecaace04640fb1a224a26a4770c2",
        @"arcface-r50.int8.safetensors": @"63ac13225b0808cbf688f4815774d80d3096504a7a59e3526aab692e73911267",
        @"inswapper-128.int8.safetensors": @"2a71a85c54dd4397fcef5767b3b09068d9770ef1f1c490c6d3a3232479e5b4ff",
        @"gpen-bfr-256.int8.safetensors": @"3f8f7fc4fcf8b6b11afbc2d462eb18eeec0dbba66c7bea463a48cb0d44ea40d0",
        @"gpen-bfr-512.int8.safetensors": @"73d66b6c381482cf8c04192aa75eea828e61728dc944cc5b57f6a9396eae9929",
        @"xseg.int8.safetensors": @"3cc0522b75c3f6d27f20d176815ebe084a064430c7b648e9ea0c12ece1a19321"
    };
}

static NSString *SHA256AtURL(NSURL *url) {
    NSInputStream *stream = [NSInputStream inputStreamWithURL:url];
    if (!stream) return nil;
    [stream open];
    CC_SHA256_CTX ctx;
    CC_SHA256_Init(&ctx);
    // Do not allocate a 1 MiB buffer on the thread stack.
    // iOS main-thread stacks are about 1 MiB; the previous local array
    // crossed the stack guard during the dylib constructor and caused SIGSEGV.
    const size_t bufferSize = 64 * 1024;
    uint8_t *buffer = (uint8_t *)malloc(bufferSize);
    if (!buffer) {
        [stream close];
        return nil;
    }

    NSInteger n = 0;
    while ((n = [stream read:buffer maxLength:bufferSize]) > 0) {
        CC_SHA256_Update(&ctx, buffer, (CC_LONG)n);
    }
    NSError *streamError = stream.streamError;
    [stream close];
    free(buffer);
    if (n < 0 || streamError) return nil;
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256_Final(digest, &ctx);
    NSMutableString *hex = [NSMutableString stringWithCapacity:CC_SHA256_DIGEST_LENGTH * 2];
    for (NSUInteger i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) {
        [hex appendFormat:@"%02x", digest[i]];
    }
    return hex;
}

static void BootstrapModels(void) {
    @autoreleasepool {
        NSBundle *bundle = [NSBundle mainBundle];
        NSURL *bundleModels = [[bundle bundleURL] URLByAppendingPathComponent:@"Models" isDirectory:YES];

        NSArray<NSURL *> *supportURLs = [[NSFileManager defaultManager]
            URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask];
        NSURL *support = supportURLs.firstObject;
        if (!support) {
            os_log_error(OS_LOG_DEFAULT, "ModelBootstrap: Application Support unavailable");
            return;
        }

        NSURL *appRoot = [support URLByAppendingPathComponent:@"AI换装" isDirectory:YES];
        NSURL *modelRoot = [appRoot URLByAppendingPathComponent:@"Models" isDirectory:YES];

        NSFileManager *fm = [NSFileManager defaultManager];
        NSError *error = nil;
        if (![fm createDirectoryAtURL:modelRoot withIntermediateDirectories:YES attributes:nil error:&error]) {
            os_log_error(OS_LOG_DEFAULT, "ModelBootstrap: cannot create model directory: %{public}@", error);
            return;
        }

        NSDictionary<NSString *, NSString *> *hashes = ModelHashes();
        NSUInteger good = 0;
        for (NSString *name in hashes) {
            NSURL *source = [bundleModels URLByAppendingPathComponent:name];
            NSURL *destination = [modelRoot URLByAppendingPathComponent:name];

            if (![fm fileExistsAtPath:source.path]) {
                os_log_error(OS_LOG_DEFAULT, "ModelBootstrap: bundled resource missing: %{public}@", name);
                continue;
            }

            NSString *sourceHash = SHA256AtURL(source);
            NSString *expected = hashes[name];
            if (![sourceHash isEqualToString:expected]) {
                os_log_error(OS_LOG_DEFAULT, "ModelBootstrap: bundled hash mismatch: %{public}@", name);
                continue;
            }

            NSString *existingHash = [fm fileExistsAtPath:destination.path] ? SHA256AtURL(destination) : nil;
            if ([existingHash isEqualToString:expected]) {
                good++;
                continue;
            }

            NSURL *staging = [modelRoot URLByAppendingPathComponent:[NSString stringWithFormat:@".%@.installing", name]];
            [fm removeItemAtURL:staging error:nil];
            error = nil;
            if (![fm copyItemAtURL:source toURL:staging error:&error]) {
                os_log_error(OS_LOG_DEFAULT, "ModelBootstrap: copy failed for %{public}@: %{public}@", name, error);
                continue;
            }

            NSString *stagingHash = SHA256AtURL(staging);
            if (![stagingHash isEqualToString:expected]) {
                [fm removeItemAtURL:staging error:nil];
                os_log_error(OS_LOG_DEFAULT, "ModelBootstrap: copied hash mismatch: %{public}@", name);
                continue;
            }

            [fm removeItemAtURL:destination error:nil];
            error = nil;
            if (![fm moveItemAtURL:staging toURL:destination error:&error]) {
                [fm removeItemAtURL:staging error:nil];
                os_log_error(OS_LOG_DEFAULT, "ModelBootstrap: install failed for %{public}@: %{public}@", name, error);
                continue;
            }
            good++;
        }

        os_log(OS_LOG_DEFAULT, "ModelBootstrap: verified and installed %{public}lu/6 models", (unsigned long)good);
    }
}

// LCSign must inject this dylib into the AIOutfit main executable, not an unrelated framework.
__attribute__((constructor))
static void ModelBootstrapConstructor(void) {
    BootstrapModels();
}
