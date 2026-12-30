/* OpenBindings.m — Cocoa bindings on NSObject (the category AppKit adds): -bind:toObject:withKeyPath:options:.
 * Model to view: the key path of the observed object is watched with KVO and the value, after the value transformer, is set on the bound object.
 * View to model: a control calls -_openBindingCommit: before it sends its action (the order of AppKit: the model has the new value when the action runs).
 * Several bindings of one kind ("enabled", "enabled2", ...) combine as AppKit documents: enabled / editable are ANDed, hidden is ORed. */
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <objc/message.h>

@interface NSObject (OpenBindingTargets)
- (void)setState:(NSInteger)s;
- (NSInteger)state;
- (void)setEnabled:(BOOL)f;
- (void)setHidden:(BOOL)f;
- (void)setEditable:(BOOL)f;
- (void)setTitle:(NSString *)t;
- (void)setStringValue:(NSString *)s;
- (NSString *)stringValue;
- (BOOL)selectItemWithTag:(NSInteger)t;
- (NSInteger)selectedTag;
- (BOOL)selectCellWithTag:(NSInteger)t;
- (void)selectItemAtIndex:(NSInteger)i;
- (NSInteger)indexOfSelectedItem;
- (NSArray *)itemArray;
- (id)selectedItem;
- (id)representedObject;
- (void)setContent:(id)c;
- (void)_openUpdate;
- (NSArray *)selectedObjects;
@end

@interface OpenBinding : NSObject { @public __unsafe_unretained id target; NSString *binding; id obj; NSString *kp; NSDictionary *opts; BOOL observing, pushing; } @end

static char kBindings;

/* "enabled2" -> "enabled" */
static NSString *Base(NSString *b)
{
    NSUInteger n = [b length];
    while (n && [b characterAtIndex:n - 1] >= '0' && [b characterAtIndex:n - 1] <= '9') n--;
    return [b substringToIndex:n];
}

static NSValueTransformer *Transformer(NSDictionary *opts)
{
    id t = opts[@"NSValueTransformer"];
    if (t) return t;
    NSString *name = opts[@"NSValueTransformerName"];
    if (![name isKindOfClass:[NSString class]]) return nil;
    t = [NSValueTransformer valueTransformerForName:name];
    if (!t) t = [[NSClassFromString(name) alloc] init];		/* a transformer class that was not registered under its name */
    return t;
}

@implementation OpenBinding
- (id)modelValue
{
    id v = nil;
    /* an object controller without content: the "no selection" placeholder stands, the transformer is not applied (measured with nib_probe) */
    if ([kp hasPrefix:@"selection."] && [obj respondsToSelector:@selector(selectedObjects)] && ![[obj selectedObjects] count]) return opts[@"NSNoSelectionPlaceholder"];
    @try { v = [obj valueForKeyPath:kp]; } @catch (NSException *e) { fprintf(stderr, "open: binding %s -> %s: %s\n", [binding UTF8String], [kp UTF8String], [[e reason] UTF8String]); }
    if (v == NSNull.null) v = nil;
    NSValueTransformer *t = Transformer(opts);
    if (t) v = [t transformedValue:v];
    if (!v) v = opts[@"NSNullPlaceholder"];
    return v;
}

/* all bindings of one kind of the same object, combined */
- (BOOL)combined:(BOOL)isOr
{
    BOOL r = !isOr;
    NSDictionary *m = objc_getAssociatedObject(target, &kBindings);
    for (NSString *k in m) {
        if (![Base(k) isEqualToString:Base(binding)]) continue;
        BOOL f = [[m[k] modelValue] boolValue];
        r = isOr ? (r || f) : (r && f);
    }
    return r;
}

- (void)push
{
    if (pushing) return;
    pushing = YES;
    NSString *b = Base(binding);
    id t = target;
    @try {
        if ([b isEqualToString:@"enabled"] && [t respondsToSelector:@selector(setEnabled:)]) [t setEnabled:[self combined:NO]];
        else if ([b isEqualToString:@"hidden"] && [t respondsToSelector:@selector(setHidden:)]) [t setHidden:[self combined:YES]];
        else if ([b isEqualToString:@"editable"] && [t respondsToSelector:@selector(setEditable:)]) [t setEditable:[self combined:NO]];
        else {
            id v = [self modelValue];
            if ([b isEqualToString:@"value"]) {
                if ([t isKindOfClass:NSClassFromString(@"NSButton")] || [t isKindOfClass:NSClassFromString(@"NSMenuItem")] || [t isKindOfClass:NSClassFromString(@"NSButtonCell")]) [t setState:[v integerValue]];
                else if ([t respondsToSelector:@selector(setStringValue:)]) [t setStringValue:[v isKindOfClass:[NSString class]] ? v : ([v isKindOfClass:[NSArray class]] ? [v componentsJoinedByString:@", "] : [v description] ?: @"")];
                else [t setValue:v forKey:@"value"];
            } else if ([b isEqualToString:@"selectedTag"]) {
                if ([t respondsToSelector:@selector(selectItemWithTag:)]) [t selectItemWithTag:[v integerValue]];
                else if ([t respondsToSelector:@selector(selectCellWithTag:)]) [t selectCellWithTag:[v integerValue]];
            } else if ([b isEqualToString:@"selectedIndex"]) {
                if ([t respondsToSelector:@selector(selectItemAtIndex:)]) [t selectItemAtIndex:v ? [v integerValue] : -1];
            } else if ([b isEqualToString:@"selectedObject"]) {
                NSUInteger i = 0;
                for (id item in [t itemArray]) {
                    id r = [item representedObject];
                    if (r == v || [r isEqual:v]) { [t selectItemAtIndex:(NSInteger)i]; break; }
                    i++;
                }
            } else if ([b isEqualToString:@"title"]) [t setTitle:v ?: @""];
            else if ([b isEqualToString:@"contentObject"]) [t setContent:[self modelValue]];
            else [t setValue:v forKey:binding];
        }
        if ([t respondsToSelector:@selector(_openUpdate)]) [t _openUpdate];
    } @catch (NSException *e) { fprintf(stderr, "open: binding %s of %s: %s\n", [binding UTF8String], class_getName([t class]), [[e reason] UTF8String]); }
    pushing = NO;
}

- (void)observeValueForKeyPath:(NSString *)k ofObject:(id)o change:(NSDictionary *)c context:(void *)x { [self push]; }

/* the new value of the view goes to the model */
- (void)commit
{
    NSString *b = Base(binding);
    id t = target, v = nil;
    if ([b isEqualToString:@"value"]) {
        if ([t isKindOfClass:NSClassFromString(@"NSButton")]) v = @([t state]);
        else if ([t respondsToSelector:@selector(stringValue)]) v = [t stringValue];
        else return;
    } else if ([b isEqualToString:@"selectedTag"]) v = @([t selectedTag]);
    else if ([b isEqualToString:@"selectedIndex"]) v = @([t indexOfSelectedItem]);
    else if ([b isEqualToString:@"selectedObject"]) v = [[t selectedItem] representedObject];
    else return;
    NSValueTransformer *tr = Transformer(opts);
    if (tr && [[tr class] allowsReverseTransformation]) v = [tr reverseTransformedValue:v];
    pushing = YES;			/* the KVO notification of our own write does not come back */
    @try { [obj setValue:v forKeyPath:kp]; }
    @catch (NSException *e) { fprintf(stderr, "open: binding %s: %s not set: %s\n", [binding UTF8String], [kp UTF8String], [[e reason] UTF8String]); }
    pushing = NO;
}
@end

@implementation NSObject (OpenBindings)
- (void)bind:(NSString *)binding toObject:(id)o withKeyPath:(NSString *)kp options:(NSDictionary *)opts
{
    if (!binding || !o || !kp) return;
    NSMutableDictionary *m = objc_getAssociatedObject(self, &kBindings);
    if (!m) { m = [NSMutableDictionary new]; objc_setAssociatedObject(self, &kBindings, m, OBJC_ASSOCIATION_RETAIN); }
    [self unbind:binding];
    OpenBinding *b = [OpenBinding new];
    b->target = self; b->binding = [binding copy]; b->obj = o; b->kp = [kp copy]; b->opts = [opts copy];
    m[binding] = b;
    @try { [o addObserver:b forKeyPath:kp options:0 context:NULL]; b->observing = YES; }
    @catch (NSException *e) { fprintf(stderr, "open: binding %s: %s not observable: %s\n", [binding UTF8String], [kp UTF8String], [[e reason] UTF8String]); }
    [b push];
}
- (void)unbind:(NSString *)binding
{
    NSMutableDictionary *m = objc_getAssociatedObject(self, &kBindings);
    OpenBinding *b = m[binding];
    if (!b) return;
    if (b->observing) @try { [b->obj removeObserver:b forKeyPath:b->kp]; } @catch (NSException *e) { }
    [m removeObjectForKey:binding];
}
- (void)_openBindingCommit:(NSString *)binding
{
    OpenBinding *b = [(NSDictionary *)objc_getAssociatedObject(self, &kBindings) objectForKey:binding];
    [b commit];
}
- (NSDictionary *)infoForBinding:(NSString *)binding
{
    OpenBinding *b = [(NSDictionary *)objc_getAssociatedObject(self, &kBindings) objectForKey:binding];
    if (!b) return nil;
    return @{ @"NSObservedObject": b->obj, @"NSObservedKeyPath": b->kp, @"NSOptions": b->opts ?: @{} };
}
+ (void)exposeBinding:(NSString *)b { }
- (NSArray *)exposedBindings { return @[]; }
@end
