#import "ActivationArbitre.h"
#import <objc/runtime.h>

// Retour automatique vers l'appli d'origine (iOS 26.4+ / 27) : le clavier ne connaît plus son hôte, mais
// l'« arbitre » des claviers d'iOS sait, pour chaque processus, quelle appli il est. Il est éteint dans les
// extensions tant que +[_UIKeyboardArbiterClient enabled] répond NON : on le force à OUI, dès le chargement
// (avant main), car UIKit décide tôt s'il crée cet arbitre. Méthode de dictus-ios (PR 538, MIT), mesurée sur
// iPhone : 9 retours sur 12, jamais la mauvaise appli. Chaque étape est vérifiée : classe ou méthode absente
// = rien ne se passe (le clavier doit toujours s'afficher). Pas de journal ici, rien n'est encore prêt.

static BOOL gInstalle = NO;
static NSString *gAuChargement = @"pas tenté";

static NSString *PTInstaller(void) {
    if (gInstalle) { return @"déjà"; }
    Class cls = NSClassFromString(@"_UIKeyboardArbiterClient");
    if (cls == Nil) { cls = NSClassFromString(@"UIKeyboardArbiterClient"); }
    if (cls == Nil) { return @"pas de classe"; }
    Method m = class_getClassMethod(cls, NSSelectorFromString(@"enabled"));
    if (m == NULL) { return @"pas de méthode"; }
    IMP oui = imp_implementationWithBlock(^BOOL(id _self) { return YES; });
    method_setImplementation(m, oui);
    gInstalle = YES;
    return @"installé";
}

__attribute__((constructor))
static void PTActiverAuChargement(void) {
    gAuChargement = PTInstaller();
}

@implementation PTActivationArbitre
+ (NSString *)activer { return PTInstaller(); }
+ (NSString *)resultatAuChargement { return gAuChargement; }
@end
