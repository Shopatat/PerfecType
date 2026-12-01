#import <Foundation/Foundation.h>

/// Active l'« arbitre » des claviers d'iOS dans l'extension (voir ActivationArbitre.m).
@interface PTActivationArbitre : NSObject
+ (NSString *)activer;
+ (NSString *)resultatAuChargement;
@end
