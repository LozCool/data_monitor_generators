import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:build/build.dart';
import 'package:source_gen/source_gen.dart';

import 'package:data_monitor/data_monitor.dart';

import 'class_visitor.dart';

/// An enum that determines the type of 'mutation' that has been applied
/// to a generic of type List, Map or Set which has an `@monitored`
/// annotation.
enum _MutationType {
  none,
  list,
  map,
  set
}

extension CountExtension on String {
  int _count(String pattern) {
    int count = 0;

    if (isNotEmpty && pattern.length == 1) {
      for (int i = 0; i < length; i++) {
        if (this[i] == pattern) {
          count++;
        }
      }
    }
    return count;
  }
}

/// `DataMonitorGenerator` uses the information that was found
/// when any classes annotated by @dataMonitor were parsed by
/// a generator.
///
/// It creates concrete classes in (multiple) '.g.dart' files
/// that implement the required overridden property getters
/// and setters for all annotated fields.
///
/// It also mutates generic types to `Monitored` types where
/// needed, to allow for notifications within such types.
class DataMonitorGenerator extends GeneratorForAnnotation<DataMonitorAnnotation> {
  const DataMonitorGenerator();

  @override
  Future<String> generateForAnnotatedElement(
      Element        element,
      ConstantReader annotation,
      BuildStep      buildStep) async
  {
    final StringBuffer buffer = StringBuffer();

    if (element is ClassElement) {
      final ClassVisitor          visitor       = ClassVisitor(resolver: buildStep.resolver);
      final Map<String, DartType> allProperties = {};

      await visitor.visitClass(element);

      String className = visitor.className.replaceFirst('_', '');

      buffer.writeln('mixin _\$$className on _$className {');

      for (MapEntry<String, FieldContainer> field in visitor.fields.entries) {
        _MutationType mutation = _MutationType.none;

        DartType              type            = field.value.type;
        Map<String, DartType> fieldProperties = field.value.properties;
        String                name            = field.key;
        String                typeName        = type.toString();

        allProperties.addAll(fieldProperties);

        if (typeName._count('<') == 1 && typeName._count('>') == 1) {
          mutation = type.isDartCoreList ? _MutationType.list :
                     type.isDartCoreMap  ? _MutationType.map  :
                     type.isDartCoreSet  ? _MutationType.set  : _MutationType.none;
        }
        if (mutation != _MutationType.none) {
          buffer.write('late final DataItem _$name = DataItem(this, Monitored$type.from(this, super.$name)');
        }
        else {
          buffer.write('late final DataItem _$name = DataItem(this, super.$name');
        }
        if (fieldProperties.isNotEmpty) {
          buffer.writeln(', [');

          for (String propertyName in fieldProperties.keys) {
            buffer.writeln('    _$propertyName,');
          }
          buffer.writeln(']);');
        }
        else {
          buffer.writeln(');');
        }
        buffer.writeln();
        buffer.writeln('@override');
        buffer.writeln('$type get $name {');
        buffer.writeln('  return _$name.getValue();');
        buffer.writeln('}');

        if (!field.value.isFinal) {
          buffer.writeln();
          buffer.writeln('@override');
          buffer.writeln('set $name($type value) {');

          if (mutation != _MutationType.none) {
            buffer.writeln('  _$name.setValue(value, true);');
          }
          else {
            buffer.writeln('  _$name.setValue(value);');

            if (field.value.isPropagated) {
              buffer.writeln();
              buffer.writeln('  ${name}Propagate(value);');
            }
          }
          buffer.writeln('}');
        }
        buffer.writeln();
      }
      for (MapEntry<String, DartType> property in allProperties.entries) {
        String name = property.key;

        buffer.writeln('late final DataProperty _$name = DataProperty();');
        buffer.writeln();
        buffer.writeln('@override');
        buffer.writeln('${property.value} get $name {');
        buffer.writeln('  return _$name.isDirty ? _$name.setValue(super.$name) : _$name.value;');
        buffer.writeln('}');
      }
    }
    buffer.writeln('}');

    return buffer.toString();
  }
}
