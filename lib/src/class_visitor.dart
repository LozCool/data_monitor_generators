import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:build/build.dart';
import 'package:source_gen/source_gen.dart';

import 'package:data_monitor/data_monitor.dart';

/// The `ClassVisitor` class is called by `DataMonitorGenerator` when the
/// generators are invoked by the 'build_runner' command.
///
/// It performs three functions:
///
///   1. It saves the name of any class which has an `@dataMonitor
///    ` annotation.
///
///   2. For those class(s), it saves the name and data type of each
///      defined field that has an `@monitor` or `@propagate` annotation.
///
///   3. It then adds property getters that have an @cache annotation
///      to a map for each field that is referred to by the getter.
class ClassVisitor {
  final Resolver _resolver;

  String                      className  = '';
  Map<String, FieldContainer> fields     = {};

  ClassVisitor({required this._resolver});

  Future<void> visitClass(
      ClassElement element) async
  {
    className = element.name!;

    for (FieldElement fieldElement in element.fields) {
      visitClassField(fieldElement);
    }
    for (GetterElement getterElement in element.getters) {
      await visitClassGetter(getterElement);
    }
  }

  void visitClassField(
      FieldElement element)
  {
    bool isMonitored  = TypeChecker.typeNamed(MonitorAnnotation  ).hasAnnotationOf(element);
    bool isPropagated = TypeChecker.typeNamed(PropagateAnnotation).hasAnnotationOf(element);

    if (isMonitored || isPropagated) {
      fields[element.name!] = FieldContainer(
                                  isFinal: element.isFinal,
                                  isMonitored: isMonitored,
                                  isPropagated: isPropagated,
                                  type: element.type,
                              );
    }
  }

  Future<void> visitClassGetter(
      GetterElement element) async
  {
    if (TypeChecker.typeNamed(CacheAnnotation).hasAnnotationOf(element)) {
      AstNode? codeFragment = await _resolver.astNodeFor(element.firstFragment);
      String?  codeSource   = codeFragment?.toSource();

      if (codeSource != null) {
        for (String fieldName in fields.keys) {
          if (codeSource.contains(fieldName)) {
            fields[fieldName]![element.name!] = element.returnType;
          }
        }
      }
    }
  }
}

class FieldContainer
{
  final bool                  isFinal;
  final bool                  isMonitored;
  final bool                  isPropagated;
  final DartType              type;
  final Map<String, DartType> properties = {};

  FieldContainer(
      {
        required this.type,
        required this.isFinal,
        required this.isMonitored,
        required this.isPropagated
      }
  );

  void operator []=(String newName, DartType newType) {
    properties[newName] = newType;
  }
}
