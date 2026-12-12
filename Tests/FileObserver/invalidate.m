#import "ObjectTesting.h"
#import "FileObserver.h"

int main()
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  NSObject *owner = [NSObject new];
  NSUInteger ownerRetainCount = [owner retainCount];
  NSString *path = @"observed.txt";
  FileObserver *observer;
  NSUInteger observerRetainCount;

  [@"x" writeToFile:path atomically:NO];

  observer = [[FileObserver alloc] initWithDelegate:owner];
  PASS([owner retainCount] == ownerRetainCount,
       "an observer does not retain its delegate, which owns it");

  observerRetainCount = [observer retainCount];
  [observer observeFile:path];
  PASS([observer retainCount] > observerRetainCount,
       "a pending poll keeps the observer alive");

  [observer invalidate];
  PASS([observer retainCount] == observerRetainCount,
       "invalidating cancels the pending poll");

  [observer release];
  [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
  [owner release];
  [pool release];
  return 0;
}
