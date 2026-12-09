import Foundation
import ObjectiveC

/// Small helpers for reaching Apple's private frameworks at runtime.
/// Every lookup is optional: if a symbol or class is missing on some macOS version,
/// the feature that needs it reports itself unavailable instead of crashing.
enum Private {
    static let root = "/System/Library/PrivateFrameworks/"

    static func load(_ framework: String) -> UnsafeMutableRawPointer? {
        dlopen(root + framework + ".framework/" + framework, RTLD_NOW)
    }

    static func symbol<T>(_ handle: UnsafeMutableRawPointer?, _ name: String, as _: T.Type) -> T? {
        guard let handle, let p = dlsym(handle, name) else { return nil }
        return unsafeBitCast(p, to: T.self)
    }

    static func classNamed(_ name: String) -> NSObject.Type? {
        NSClassFromString(name) as? NSObject.Type
    }

    /// Calls a class method that returns an object, e.g. `+[SidecarDisplayManager sharedManager]`.
    static func classObject(_ className: String, _ selector: String) -> NSObject? {
        guard let cls = NSClassFromString(className) as AnyObject? else { return nil }
        let sel = NSSelectorFromString(selector)
        guard cls.responds(to: sel) else { return nil }
        return cls.perform(sel)?.takeUnretainedValue() as? NSObject
    }
}

extension NSObject {
    /// `-(BOOL)selector`
    func privateBool(_ selector: String) -> Bool? {
        let sel = NSSelectorFromString(selector)
        guard responds(to: sel) else { return nil }
        typealias Fn = @convention(c) (AnyObject, Selector) -> Bool
        return unsafeBitCast(method(for: sel), to: Fn.self)(self, sel)
    }

    /// `-(BOOL)selector:(BOOL)value`
    @discardableResult
    func privateSetBool(_ selector: String, _ value: Bool) -> Bool? {
        let sel = NSSelectorFromString(selector)
        guard responds(to: sel) else { return nil }
        typealias Fn = @convention(c) (AnyObject, Selector, Bool) -> Bool
        return unsafeBitCast(method(for: sel), to: Fn.self)(self, sel, value)
    }

    /// `-(id)selector`
    func privateObject(_ selector: String) -> AnyObject? {
        let sel = NSSelectorFromString(selector)
        guard responds(to: sel) else { return nil }
        return perform(sel)?.takeUnretainedValue()
    }

    /// `-(BOOL)selector:(id)arg`
    func privateBool(_ selector: String, with arg: AnyObject) -> Bool? {
        let sel = NSSelectorFromString(selector)
        guard responds(to: sel) else { return nil }
        typealias Fn = @convention(c) (AnyObject, Selector, AnyObject) -> Bool
        return unsafeBitCast(method(for: sel), to: Fn.self)(self, sel, arg)
    }

    /// `-(void)selector:(id)arg completion:(void (^)(NSError *))block`
    func privateCall(_ selector: String, with arg: AnyObject, completion: @escaping (NSError?) -> Void) -> Bool {
        let sel = NSSelectorFromString(selector)
        guard responds(to: sel) else { return false }
        typealias Fn = @convention(c) (AnyObject, Selector, AnyObject, @convention(block) (NSError?) -> Void) -> Void
        let block: @convention(block) (NSError?) -> Void = { error in completion(error) }
        unsafeBitCast(method(for: sel), to: Fn.self)(self, sel, arg, block)
        return true
    }

    func privateValue(_ key: String) -> Any? {
        let sel = NSSelectorFromString(key)
        guard responds(to: sel) else { return nil }
        return value(forKey: key)
    }
}
