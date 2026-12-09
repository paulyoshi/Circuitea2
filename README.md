# Circuitea2 — Aprende Circuitos con FIE-CHAN

**Circuitea2** es una herramienta educativa interactiva desarrollada en **Godot 4** para enseñar la lectura de diagramas esquemáticos y su montaje físico en protoboard, cerrando la brecha de abstracción entre la teoría y la práctica.

> **Nota:** Este proyecto **no es un simulador físico analógico ni un motor SPICE** de cálculo de mallas. Es un **entorno de armado topológico**, centrado en la equivalencia de nodos/conexiones y la conversión visual bidireccional entre esquemático y protoboard.

## Características principales
- **Conversión bidireccional (`Esquemático ⇄ Protoboard`):** Un grafo/netlist común (`CircuitData`) permite traducir conexiones entre la vista esquemática y la protoboard en tiempo real.
- **Anatomía visual de la protoboard:** Resaltado interactivo de los buses internos (grupos de 5 pines y rieles `+` / `-`) y trazado ortogonal prolijo para cables y jumpers.
- **Lecciones progresivas y Modo Libre:** Desde entender cómo se conectan internamente los orificios de la protoboard hasta armar circuitos en serie, paralelo y montajes libres.
- **Sistema de diálogo estilo retro:** Lecciones guiadas por **FIE-CHAN** con caja de texto tipo máquina de escribir y expresiones.
- **Estética de cuaderno vivo:** Fondo claro con shader *boiled lines / squiggle* a 6 FPS.

## Tecnologías
- **Motor:** Godot 4
- **Lenguaje:** GDScript
- **Gráficos:** Shaders GLSL/Godot (`squiggle.gdshader`, `boiled_lines.gdshader`)
//La aldea >>>>> Mision del bodrio
//pol ya saca fnafie 2
//Tienda de abarrotes Toco Cerecedo

