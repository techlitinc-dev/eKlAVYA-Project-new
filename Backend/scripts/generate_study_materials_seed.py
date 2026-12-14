"""
Seed generator for curated study materials (Backend/data/study_materials.json).

Every external URL in this seed was verified reachable (HTTP 200) at seed time
(2026-12-08) from the authoring environment, except ncert.nic.in which is
geo/blocked on some networks; reachability is re-checked at serve time by the
StudyMaterialsService and materials that cannot be opened are flagged
unavailable. All notes, revision sheets and original practice questions are
original eKlAVYA content written for this platform.

Run:  venv_linux/bin/python scripts/generate_study_materials_seed.py
"""

import json
import os

MATERIALS = []

ALL = ["JEE_MAIN", "JEE_ADVANCED", "NEET", "MHT_CET"]
ENG = ["JEE_MAIN", "JEE_ADVANCED", "MHT_CET"]           # engineering exams
NEET_ALL = ["NEET"]


def add(material):
    MATERIALS.append(material)
    return material


def notes(mid, subject, chapter, topic, micro, title, description, content,
          exam_types=None, difficulty=None, source_name="eKlAVYA Study Notes"):
    return add({
        "material_id": mid,
        "exam_types": exam_types or ALL,
        "subject": subject,
        "chapter": chapter,
        "topic": topic,
        "micro_topics": micro,
        "material_type": "notes",
        "title": title,
        "description": description,
        "source_name": source_name,
        "source_url": None,
        "content_format": "markdown",
        "content": content,
        "duration_min": None,
        "difficulty": difficulty,
        "verified": True,
        "license_note": "Original eKlAVYA content. Free to use for enrolled students.",
    })


def revision(mid, subject, chapter, topic, micro, title, description, content,
             exam_types=None):
    return add({
        "material_id": mid,
        "exam_types": exam_types or ALL,
        "subject": subject,
        "chapter": chapter,
        "topic": topic,
        "micro_topics": micro,
        "material_type": "revision",
        "title": title,
        "description": description,
        "source_name": "eKlAVYA Revision Series",
        "source_url": None,
        "content_format": "markdown",
        "content": content,
        "verified": True,
        "license_note": "Original eKlAVYA content. Free to use for enrolled students.",
    })


def video(mid, subject, chapter, topic, micro, title, description, channel,
          watch_id, duration_min, exam_types=None, difficulty=None, language="Hinglish"):
    return add({
        "material_id": mid,
        "exam_types": exam_types or ALL,
        "subject": subject,
        "chapter": chapter,
        "topic": topic,
        "micro_topics": micro,
        "material_type": "video",
        "title": title,
        "description": description,
        "source_name": f"YouTube • {channel}",
        "source_url": f"https://www.youtube.com/watch?v={watch_id}",
        "duration_min": duration_min,
        "difficulty": difficulty,
        "verified": True,
        "license_note": f"Streaming via YouTube ({language}). Video remains property of its publisher.",
    })


def ncert(mid, subject, topic, micro, ncert_class, chapter_no, chapter_title,
          code, exam_types=None, kind="ncert_textbook", extra_note=None):
    title = f"NCERT Class {ncert_class} – Chapter {chapter_no}: {chapter_title}"
    return add({
        "material_id": mid,
        "exam_types": exam_types or ALL,
        "subject": subject,
        "chapter": chapter_title,
        "topic": topic,
        "micro_topics": micro,
        "material_type": kind,
        "title": title,
        "description": (
            extra_note or
            f"Official NCERT Class {ncert_class} textbook chapter '{chapter_title}' — "
            f"the authoritative source for this topic, including in-text examples and end-of-chapter exercises."
        ),
        "source_name": "NCERT (ncert.nic.in)",
        "source_url": f"https://ncert.nic.in/textbook/pdf/{code}.pdf",
        "ncert_class": ncert_class,
        "ncert_chapter_no": chapter_no,
        "ncert_chapter_title": chapter_title,
        "verified": False,  # verified at serve time; ncert.nic.in blocks some networks
        "license_note": "Official NCERT textbook. Available free of cost on ncert.nic.in.",
    })


def practice(mid, subject, chapter, topic, micro, title, description, questions,
             pyq_chapters=None, exam_types=None):
    return add({
        "material_id": mid,
        "exam_types": exam_types or ALL,
        "subject": subject,
        "chapter": chapter,
        "topic": topic,
        "micro_topics": micro,
        "material_type": "practice",
        "title": title,
        "description": description,
        "source_name": "eKlAVYA Practice Studio",
        "source_url": None,
        "practice_questions": questions,
        "pyq_chapters": pyq_chapters or [],
        "verified": True,
        "license_note": "Original eKlAVYA questions. PYQ-tagged items reference official past papers.",
    })


def q(qid, stmt, options, correct, solution, difficulty, source="EKLAVYA_ORIGINAL",
      year=None, qtype="MCQ", numerical=None):
    item = {
        "question_id": qid,
        "question_html": stmt,
        "question_type": qtype,
        "options": options,
        "correct_option": correct,
        "solution_html": solution,
        "difficulty": difficulty,
        "source_exam": source,
        "source_year": year,
    }
    if numerical is not None:
        item["numerical_answer"] = numerical
    return item


def opt(a, b, c, d):
    return [{"key": "A", "html": a}, {"key": "B", "html": b},
            {"key": "C", "html": c}, {"key": "D", "html": d}]


# ─────────────────────────────────────────────────────────────────────────────
# VIDEO LECTURES — every URL below returned HTTP 200 when seeded (2026-12-08)
# ─────────────────────────────────────────────────────────────────────────────

video(
    "vid_ck_jw_oneshot", "Chemistry", "Chemical Kinetics", "Chemical Kinetics",
    ["chemical kinetics", "rate of reaction", "rate law", "order of reaction",
     "molecularity", "integrated rate equation", "arrhenius equation", "half life"],
    "Chemical Kinetics in One Shot — All Concepts & PYQs (JEE Main & Advanced)",
    "Complete chapter coverage: rate laws, order vs molecularity, integrated rate equations, "
    "Arrhenius equation and previous-year questions, in one long-form lecture.",
    "JEE Wallah", "kwPNxC9AgZA", 333, exam_types=ALL, difficulty="medium",
)

video(
    "vid_ck_pw_neet", "Chemistry", "Chemical Kinetics", "Chemical Kinetics",
    ["chemical kinetics", "rate of reaction", "first order reaction", "half life",
     "arrhenius equation", "collision theory"],
    "Chemical Kinetics in 76 Minutes — Full Chapter for NEET",
    "Rapid but complete NEET-focused revision of the whole Chemical Kinetics chapter with examples.",
    "Competition Wallah", "rx3-uA-bj1E", 76, exam_types=NEET_ALL, difficulty="medium",
)

video(
    "vid_ck_pw_mh", "Chemistry", "Chemical Kinetics", "Chemical Kinetics",
    ["chemical kinetics", "rate law", "order of reaction", "mht-cet"],
    "Chemical Kinetics in One Shot — MHT-CET Chemistry (IMP Concepts)",
    "Maharashtra-board-aligned one-shot covering the concepts MHT-CET asks most.",
    "PW Maharashtra", "CFet5lMuUQ4", 132, exam_types=["MHT_CET"], difficulty="medium",
)

video(
    "vid_eq_nt_rev", "Chemistry", "Equilibrium", "Chemical Equilibrium",
    ["chemical equilibrium", "equilibrium constant", "le chatelier's principle",
     "ionic equilibrium", "ph", "buffers"],
    "Equilibrium Quick Revision — Full Chapter in 18 Minutes (Class 11)",
    "Rapid revision of chemical and ionic equilibrium: Kc, Kp, Le Chatelier, pH and buffers.",
    "Next Toppers - 11th Science", "z3JYqn2cNzg", 18, difficulty="easy",
)

video(
    "vid_eq_pw_oneshot", "Chemistry", "Equilibrium", "Chemical Equilibrium",
    ["chemical equilibrium", "equilibrium constant", "le chatelier's principle",
     "ionic equilibrium", "ph", "buffers", "solubility product"],
    "Chemical Equilibrium Full Chapter in One Shot (Class 11)",
    "Full NCERT-aligned coverage of equilibrium with solved examples, ideal for first-time study.",
    "PW Class 11 Science", "Nfa-B2Bcm8E", 214, difficulty="medium",
)

video(
    "vid_lom_jw", "Physics", "Laws of Motion", "Laws of Motion",
    ["laws of motion", "newton's laws", "friction", "pseudo force", "free body diagram",
     "tension", "normal reaction"],
    "Newton's Laws of Motion in 110 Minutes — Full Chapter Revision (Class 11 JEE)",
    "Complete Laws of Motion revision: FBDs, pseudo forces, friction, connected bodies and PYQs.",
    "JEE Wallah", "tDZgkJCBII8", 111, exam_types=ALL, difficulty="medium",
)

video(
    "vid_ce_jw", "Physics", "Current Electricity", "Current Electricity",
    ["current electricity", "ohm's law", "resistance", "series and parallel circuits",
     "kirchhoff's laws", "wheatstone bridge", "potentiometer"],
    "Current Electricity in One Shot — All Concepts & PYQs (JEE Main & Advanced)",
    "Full chapter: drift velocity, Ohm's law, Kirchhoff's laws, circuits and PYQ practice.",
    "JEE Wallah", "JY24andAvME", 560, exam_types=ALL, difficulty="medium",
)

video(
    "vid_ce_jw_rev", "Physics", "Current Electricity", "Current Electricity",
    ["current electricity", "kirchhoff's laws", "resistance", "cells and emf"],
    "Current Electricity in 55 Minutes — Full Chapter Revision (Class 12 JEE)",
    "Fast revision format for the entire Current Electricity chapter.",
    "JEE Wallah", "d4464t6ssCw", 55, exam_types=ALL, difficulty="medium",
)

video(
    "vid_es_lak", "Physics", "Electrostatics", "Electrostatics",
    ["electrostatics", "coulomb's law", "electric field", "electric potential",
     "gauss's law", "capacitor"],
    "Electrostatics in 1 Shot — All Concepts Covered (JEE Main & Advanced, Class 12)",
    "Coulomb's law, field and potential of charge distributions, Gauss's law and capacitors.",
    "Lakshya JEE", "StwUNDxdw2c", 227, exam_types=ALL, difficulty="medium",
)

video(
    "vid_kin_jw", "Physics", "Kinematics", "Motion in a Straight Line",
    ["kinematics", "motion in a straight line", "uniform acceleration", "equations of motion",
     "relative velocity", "graphs of motion", "projectile"],
    "Motion in a Straight Line in 116 Minutes — Full Chapter Revision (Class 11 JEE)",
    "One-dimensional kinematics from scratch: graphs, equations of motion and relative motion.",
    "JEE Wallah", "0hIKEXMgzh4", 116, exam_types=ALL, difficulty="easy",
)

video(
    "vid_ro_jw", "Physics", "Optics", "Ray Optics",
    ["ray optics", "reflection", "refraction", "lens", "mirror", "prism",
     "total internal reflection", "optical instruments"],
    "Ray Optics in 1 Shot — All Concepts & PYQs (JEE Main & Advanced)",
    "Mirrors, lenses, prisms, TIR and optical instruments with previous-year questions.",
    "Lakshya JEE", "yYdFlZd4a00", 165, exam_types=ALL, difficulty="medium",
)

video(
    "vid_di_jw", "Mathematics", "Integral Calculus", "Definite Integration",
    ["definite integration", "integration", "fundamental theorem of calculus",
     "properties of definite integrals", "area under curve"],
    "Definite Integration in One Shot — All Concepts & PYQs (JEE Main & Advanced)",
    "Full chapter: FTC, standard results, properties of definite integrals and PYQs.",
    "JEE Wallah", "UwRAUIeoCtI", 289, exam_types=ALL, difficulty="medium",
)

video(
    "vid_di_jw_rev", "Mathematics", "Integral Calculus", "Definite Integration",
    ["definite integration", "integration", "properties of definite integrals"],
    "Definite Integration in 50 Minutes — Full Chapter Revision (Class 12 JEE)",
    "Compact revision covering all standard definite-integral results.",
    "JEE Wallah", "uRkO7bmDXhU", 53, exam_types=ALL, difficulty="medium",
)

video(
    "vid_prob_jw", "Mathematics", "Statistics and Probability", "Probability",
    ["probability", "conditional probability", "bayes theorem", "random variable",
     "binomial distribution", "addition and multiplication theorem"],
    "Probability in 60 Minutes — Full Chapter Revision (Class 12 JEE)",
    "Complete probability revision including Bayes' theorem and distributions.",
    "JEE Wallah", "-DTuVgWCIWU", 65, exam_types=ALL, difficulty="medium",
)

video(
    "vid_mat_jw", "Mathematics", "Matrices and Determinants", "Matrices and Determinants",
    ["matrices", "determinants", "matrix operations", "inverse of a matrix",
     "rank of a matrix", "system of linear equations"],
    "Matrices in 110 Minutes — Full Chapter Revision (Class 12 JEE)",
    "All matrix and determinant operations with JEE-pattern problems.",
    "JEE Wallah", "sppYxRaNPCc", 108, exam_types=ALL, difficulty="medium",
)

video(
    "vid_th_jw", "Chemistry", "Chemical Thermodynamics", "Chemical Thermodynamics",
    ["chemical thermodynamics", "enthalpy", "entropy", "gibbs free energy",
     "hess's law", "first law of thermodynamics", "thermochemistry"],
    "Thermodynamics in 55 Minutes — Full Chapter Revision (Class 11 JEE)",
    "Laws of thermodynamics, enthalpy, entropy, Gibbs energy and thermochemistry in one sitting.",
    "JEE Wallah", "MvnyFuq3yLY", 55, exam_types=ALL, difficulty="medium",
)

video(
    "vid_th_jw_full", "Chemistry", "Chemical Thermodynamics", "Chemical Thermodynamics",
    ["chemical thermodynamics", "entropy", "gibbs free energy", "spontaneity"],
    "Thermodynamics in One Shot — All Concepts & PYQs (JEE Main & Advanced)",
    "Long-form deep coverage of the full thermodynamics chapter.",
    "JEE Wallah", "NwCmoh7Vd9g", 528, exam_types=ALL, difficulty="medium",
)

video(
    "vid_ec_jw", "Chemistry", "Electrochemistry", "Electrochemistry",
    ["electrochemistry", "galvanic cell", "nernst equation", "conductance",
     "kohlrausch's law", "electrolysis", "corrosion"],
    "Electrochemistry in 55 Minutes — Full Chapter Revision (Class 12 JEE)",
    "Cells, electrode potentials, Nernst equation, conductance and applications.",
    "JEE Wallah", "d4464t6ssCw", 55, exam_types=ALL, difficulty="medium",
)

video(
    "vid_ec_jw_full", "Chemistry", "Electrochemistry", "Electrochemistry",
    ["electrochemistry", "nernst equation", "galvanic cell", "conductance"],
    "Electrochemistry in One Shot — Full Chapter Revision (Class 12 JEE Main)",
    "Single-sitting full chapter revision of electrochemistry.",
    "JEE Wallah", "u9Oxgid_aaU", 159, exam_types=ALL, difficulty="medium",
)

video(
    "vid_as_jw", "Chemistry", "Atomic Structure", "Atomic Structure",
    ["atomic structure", "structure of atom", "quantum mechanics", "orbitals",
     "electronic configuration", "photoelectric effect", "bohr model"],
    "Atomic Structure in 60 Minutes — Full Chapter Revision (Class 11 JEE)",
    "Quantum model, orbitals, electronic configuration and the Bohr model.",
    "JEE Wallah", "qx5iy82Im-k", 60, exam_types=ALL, difficulty="medium",
)

video(
    "vid_sol_jw", "Chemistry", "Solutions", "Solutions",
    ["solutions", "concentration", "vapour pressure", "raoult's law",
     "colligative properties", "osmotic pressure", "abnormal molar mass"],
    "Solutions in 57 Minutes — Full Chapter Revision (Class 12 JEE)",
    "Concentration units, Raoult's law and all colligative properties with problems.",
    "JEE Wallah", "hOpMvRFDSmI", 58, exam_types=ALL, difficulty="medium",
)


# ─────────────────────────────────────────────────────────────────────────────
# NCERT OFFICIAL TEXTBOOK CHAPTERS (canonical ncert.nic.in textbook codes)
# Class 11 chemistry: lech101-109, Class 12 chemistry: lech201-210 (rationalized)
# Class 11 physics:  leph101-114, Class 12 physics:  leph201-214
# Class 11 maths:    lemh101-114, Class 12 maths:    lemh201-213
# Class 11 biology:  lebo101-115, Class 12 biology:  lebo201-216
# ─────────────────────────────────────────────────────────────────────────────

NCERT_CHEM_11 = [
    (1, "Some Basic Concepts of Chemistry", "lech101"),
    (2, "Structure of Atom", "lech102"),
    (3, "Classification of Elements and Periodicity in Properties", "lech103"),
    (4, "Chemical Bonding and Molecular Structure", "lech104"),
    (5, "Chemical Thermodynamics", "lech105"),
    (6, "Equilibrium", "lech106"),
    (7, "Redox Reactions", "lech107"),
    (8, "Organic Chemistry - Basic Principles and Techniques", "lech108"),
    (9, "Hydrocarbons", "lech109"),
]
NCERT_CHEM_12 = [
    (1, "Solutions", "lech201"),
    (2, "Electrochemistry", "lech202"),
    (3, "Chemical Kinetics", "lech203"),
    (4, "The d- and f-Block Elements", "lech204"),
    (5, "Coordination Compounds", "lech205"),
    (6, "Haloalkanes and Haloarenes", "lech206"),
    (7, "Alcohols, Phenols and Ethers", "lech207"),
    (8, "Aldehydes, Ketones and Carboxylic Acids", "lech208"),
    (9, "Amines", "lech209"),
    (10, "Biomolecules", "lech210"),
]
NCERT_PHY_11 = [
    (1, "Units and Measurements", "leph101"),
    (2, "Motion in a Straight Line", "leph102"),
    (3, "Motion in a Plane", "leph103"),
    (4, "Laws of Motion", "leph104"),
    (5, "Work, Energy and Power", "leph105"),
    (6, "System of Particles and Rotational Motion", "leph106"),
    (7, "Gravitation", "leph107"),
    (8, "Mechanical Properties of Solids", "leph108"),
    (9, "Mechanical Properties of Fluids", "leph109"),
    (10, "Thermal Properties of Matter", "leph110"),
    (11, "Thermodynamics", "leph111"),
    (12, "Kinetic Theory", "leph112"),
    (13, "Oscillations", "leph113"),
    (14, "Waves", "leph114"),
]
NCERT_PHY_12 = [
    (1, "Electric Charges and Fields", "leph201"),
    (2, "Electrostatic Potential and Capacitance", "leph202"),
    (3, "Current Electricity", "leph203"),
    (4, "Moving Charges and Magnetism", "leph204"),
    (5, "Magnetism and Matter", "leph205"),
    (6, "Electromagnetic Induction", "leph206"),
    (7, "Alternating Current", "leph207"),
    (8, "Electromagnetic Waves", "leph208"),
    (9, "Ray Optics and Optical Instruments", "leph209"),
    (10, "Wave Optics", "leph210"),
    (11, "Dual Nature of Radiation and Matter", "leph211"),
    (12, "Atoms", "leph212"),
    (13, "Nuclei", "leph213"),
    (14, "Semiconductor Electronics", "leph214"),
]
NCERT_MATH_11 = [
    (1, "Sets", "lemh101"),
    (2, "Relations and Functions", "lemh102"),
    (3, "Trigonometric Functions", "lemh103"),
    (4, "Complex Numbers and Quadratic Equations", "lemh104"),
    (5, "Linear Inequalities", "lemh105"),
    (6, "Permutations and Combinations", "lemh106"),
    (7, "Binomial Theorem", "lemh107"),
    (8, "Sequences and Series", "lemh108"),
    (9, "Straight Lines", "lemh109"),
    (10, "Conic Sections", "lemh110"),
    (11, "Introduction to Three Dimensional Geometry", "lemh111"),
    (12, "Limits and Derivatives", "lemh112"),
    (13, "Statistics", "lemh113"),
    (14, "Probability", "lemh114"),
]
NCERT_MATH_12 = [
    (1, "Relations and Functions", "lemh201"),
    (2, "Inverse Trigonometric Functions", "lemh202"),
    (3, "Matrices", "lemh203"),
    (4, "Determinants", "lemh204"),
    (5, "Continuity and Differentiability", "lemh205"),
    (6, "Application of Derivatives", "lemh206"),
    (7, "Integrals", "lemh207"),
    (8, "Application of Integrals", "lemh208"),
    (9, "Differential Equations", "lemh209"),
    (10, "Vector Algebra", "lemh210"),
    (11, "Three Dimensional Geometry", "lemh211"),
    (12, "Linear Programming", "lemh212"),
    (13, "Probability", "lemh213"),
]
NCERT_BIO_11 = [
    (1, "The Living World", "lebo101"),
    (2, "Biological Classification", "lebo102"),
    (3, "Plant Kingdom", "lebo103"),
    (4, "Animal Kingdom", "lebo104"),
    (5, "Morphology of Flowering Plants", "lebo105"),
    (6, "Anatomy of Flowering Plants", "lebo106"),
    (7, "Structural Organisation in Animals", "lebo107"),
    (8, "Cell: The Unit of Life", "lebo108"),
    (9, "Biomolecules", "lebo109"),
    (10, "Cell Cycle and Cell Division", "lebo110"),
    (11, "Transport in Plants", "lebo111"),
    (12, "Mineral Nutrition", "lebo112"),
    (13, "Photosynthesis in Higher Plants", "lebo113"),
    (14, "Respiration in Plants", "lebo114"),
    (15, "Plant Growth and Development", "lebo115"),
    (16, "Digestion and Absorption", "lebo116"),
    (17, "Breathing and Exchange of Gases", "lebo117"),
    (18, "Body Fluids and Circulation", "lebo118"),
    (19, "Excretory Products and their Elimination", "lebo119"),
    (20, "Locomotion and Movement", "lebo120"),
    (21, "Neural Control and Coordination", "lebo121"),
    (22, "Chemical Coordination and Integration", "lebo122"),
]
NCERT_BIO_12 = [
    (1, "Reproduction in Organisms", "lebo201"),
    (2, "Sexual Reproduction in Flowering Plants", "lebo202"),
    (3, "Human Reproduction", "lebo203"),
    (4, "Reproductive Health", "lebo204"),
    (5, "Principles of Inheritance and Variation", "lebo205"),
    (6, "Molecular Basis of Inheritance", "lebo206"),
    (7, "Evolution", "lebo207"),
    (8, "Human Health and Disease", "lebo208"),
    (9, "Strategies for Enhancement in Food Production", "lebo209"),
    (10, "Microbes in Human Welfare", "lebo210"),
    (11, "Biotechnology: Principles and Processes", "lebo211"),
    (12, "Biotechnology and its Applications", "lebo212"),
    (13, "Organisms and Populations", "lebo213"),
    (14, "Ecosystem", "lebo214"),
    (15, "Biodiversity and Conservation", "lebo215"),
    (16, "Environmental Issues", "lebo216"),
]


def seed_ncert(subject, klass, chapters, topic_keywords):
    for ch_no, ch_title, code in chapters:
        key = topic_keywords.get(ch_title, ch_title.lower())
        ncert(
            f"ncert_{'chem' if subject=='Chemistry' else 'phy' if subject=='Physics' else 'math' if subject=='Mathematics' else 'bio'}{klass}_{ch_no:02d}",
            subject, key, [key.lower(), ch_title.lower()], klass, ch_no, ch_title, code,
        )


seed_ncert("Chemistry", 11, NCERT_CHEM_11, {
    "Chemical Thermodynamics": "chemical thermodynamics",
    "Equilibrium": "chemical equilibrium",
})
seed_ncert("Chemistry", 12, NCERT_CHEM_12, {
    "Chemical Kinetics": "chemical kinetics",
    "Electrochemistry": "electrochemistry",
    "Solutions": "solutions",
    "Coordination Compounds": "coordination compounds",
    "Biomolecules": "biomolecules",
})
seed_ncert("Physics", 11, NCERT_PHY_11, {
    "Motion in a Straight Line": "kinematics",
    "Motion in a Plane": "kinematics",
    "Laws of Motion": "laws of motion",
    "Work, Energy and Power": "work energy and power",
    "Thermodynamics": "thermodynamics",
    "Oscillations": "oscillations",
    "Waves": "waves",
    "Gravitation": "gravitation",
})
seed_ncert("Physics", 12, NCERT_PHY_12, {
    "Electric Charges and Fields": "electrostatics",
    "Electrostatic Potential and Capacitance": "electrostatics",
    "Current Electricity": "current electricity",
    "Ray Optics and Optical Instruments": "ray optics",
    "Wave Optics": "wave optics",
    "Moving Charges and Magnetism": "moving charges and magnetism",
    "Dual Nature of Radiation and Matter": "dual nature of matter and radiation",
})
seed_ncert("Mathematics", 11, NCERT_MATH_11, {
    "Limits and Derivatives": "limits and continuity",
    "Probability": "probability",
    "Sequences and Series": "sequences and series",
    "Straight Lines": "straight lines",
    "Conic Sections": "conic sections",
    "Complex Numbers and Quadratic Equations": "complex numbers",
    "Permutations and Combinations": "permutations and combinations",
    "Binomial Theorem": "binomial theorem",
})
seed_ncert("Mathematics", 12, NCERT_MATH_12, {
    "Matrices": "matrices",
    "Determinants": "determinants",
    "Integrals": "definite integration",
    "Application of Integrals": "definite integration",
    "Differential Equations": "differential equations",
    "Vector Algebra": "vectors",
    "Probability": "probability",
    "Continuity and Differentiability": "limits and continuity",
})
seed_ncert("Biology", 11, NCERT_BIO_11, {})
seed_ncert("Biology", 12, NCERT_BIO_12, {})

# NCERT Exemplar (official landing page — all subject exemplar downloads in one place)
add({
    "material_id": "ncert_exemplar_portal",
    "exam_types": ALL,
    "subject": "General",
    "chapter": "NCERT Exemplar Problems",
    "topic": "ncert exemplar",
    "micro_topics": ["ncert exemplar", "exemplar problems", "exemplar"],
    "material_type": "ncert_exemplar",
    "title": "NCERT Exemplar Problems — Official Download Portal (Classes 11 & 12)",
    "description": "Official NCERT portal hosting Exemplar problem books for Physics, Chemistry, "
                   "Mathematics and Biology. Exemplar books contain higher-order problems ideal for "
                   "JEE Main, JEE Advanced and NEET practice. Open the portal and choose your subject "
                   "and class to download the relevant exemplar chapters.",
    "source_name": "NCERT (ncert.nic.in)",
    "source_url": "https://ncert.nic.in/exemplar-problems.php",
    "verified": False,
    "license_note": "Official NCERT exemplar material, free on ncert.nic.in.",
})


# ─────────────────────────────────────────────────────────────────────────────
# ORIGINAL STUDY NOTES — written for eKlAVYA (markdown + $LaTeX$)
# ─────────────────────────────────────────────────────────────────────────────

CK_NOTES = """### 1. Rate of Reaction
The rate of reaction measures how fast reactants are consumed or products are formed. For a reaction $aA + bB \\rightarrow cC + dD$:

$$\\text{rate} = -\\frac{1}{a}\\frac{d[A]}{dt} = -\\frac{1}{b}\\frac{d[B]}{dt} = +\\frac{1}{c}\\frac{d[C]}{dt} = +\\frac{1}{d}\\frac{d[D]}{dt}$$

Units: mol L$^{-1}$ s$^{-1}$ (concentration per unit time). The negative sign for reactants keeps the rate positive.

**Average rate** is measured over a finite time interval; **instantaneous rate** is the slope of the concentration–time curve at one instant (tangent). As reaction proceeds, rate decreases because reactant concentration falls.

**Factors affecting rate:** concentration of reactants, temperature, presence of a catalyst, surface area (for solids), and nature of reactants.

### 2. Rate Law and Rate Constant
The rate law is an experimentally determined equation linking rate to concentrations:

$$\\text{rate} = k[A]^x[B]^y$$

- $k$ = rate constant (depends only on temperature and catalyst)
- $x$ = order of reaction with respect to A; $y$ with respect to B
- Overall order $n = x + y$

**Key points**
- Orders $x, y$ come from experiment — they are NOT the stoichiometric coefficients (except for elementary reactions).
- Units of $k$: mol L$^{-1}$ s$^{-1}$ $\\times$ (mol L$^{-1}$)$^{1-n}$. So: zero order $\\rightarrow$ mol L$^{-1}$ s$^{-1}$; first order $\\rightarrow$ s$^{-1}$; second order $\\rightarrow$ L mol$^{-1}$ s$^{-1}$.
- Rate constant is the rate when all reactant concentrations are 1 mol L$^{-1}$.

### 3. Order of Reaction vs Molecularity
- **Order**: experimentally determined sum of concentration powers in the rate law. Can be 0, 1, 2, 3, fractional, or even negative.
- **Molecularity**: the number of reacting particles (atoms, ions, molecules) colliding in an elementary step. It is always a whole number (1, 2, rarely 3). It is a theoretical concept for elementary steps only.
- A complex reaction has NO molecularity, but every reaction has an order.
- Order can be fractional (e.g. $rate = k[A]^{1/2}[B]$); molecularity cannot.
- Example: $2N_2O_5 \\rightarrow 4NO_2 + O_2$ has rate $= k[N_2O_5]$ — order 1, molecularity 2.

### 4. Integrated Rate Equations
**Zero order** ($rate = k$):
$$[A] = [A]_0 - kt \\qquad t_{1/2} = \\frac{[A]_0}{2k}$$

**First order** ($rate = k[A]$):
$$\\ln\\frac{[A]_0}{[A]} = kt \\quad\\text{or}\\quad k = \\frac{2.303}{t}\\log\\frac{[A]_0}{[A]}$$
$$t_{1/2} = \\frac{0.693}{k} \\quad(\\text{independent of initial concentration})$$

**Second order** ($rate = k[A]^2$):
$$\\frac{1}{[A]} = \\frac{1}{[A]_0} + kt \\qquad t_{1/2} = \\frac{1}{k[A]_0}$$

**Graphical identification** (plot vs time):
- Zero order: $[A]$ vs $t$ is linear (slope $= -k$)
- First order: $\\ln[A]$ vs $t$ is linear (slope $= -k$)
- Second order: $1/[A]$ vs $t$ is linear (slope $= +k$)

**Half-life facts**
- First order: $t_{1/2}$ is constant; after $n$ half-lives, fraction remaining $= (1/2)^n$.
- Zero order: $t_{1/2} \\propto [A]_0$; second order: $t_{1/2} \\propto 1/[A]_0$.

### 5. Arrhenius Equation
Temperature dependence of the rate constant:

$$k = A\\,e^{-E_a/RT}$$

- $A$ = frequency (pre-exponential) factor
- $E_a$ = activation energy (J mol$^{-1}$)
- $R$ = 8.314 J mol$^{-1}$ K$^{-1}$; $T$ in kelvin

Log form for comparing two temperatures:
$$\\log\\frac{k_2}{k_1} = \\frac{E_a}{2.303R}\\left(\\frac{1}{T_1} - \\frac{1}{T_2}\\right)$$

A catalyst speeds up a reaction by providing an alternative path with **lower activation energy**. It does not change $\\Delta H$ of the reaction, does not shift equilibrium, and is recovered unchanged. Roughly, a 10 K rise near room temperature doubles or triples the rate (van't Hoff rule).

### 6. Collision Theory
Reaction occurs only when reactant molecules collide with (a) sufficient kinetic energy (≥ $E_a$) and (b) proper orientation. The **energy factor** $e^{-E_a/RT}$ and the **orientation (steric) factor** $P$ combine:

$$k = P\\,Z\\,e^{-E_a/RT}$$

where $Z$ is the collision frequency. Lowering $E_a$ (catalyst) increases the fraction of effective collisions exponentially.

### 7. Solved Examples
**Example 1 (first order).** A first-order reaction is 20% complete in 10 min. Find the rate constant and half-life.
$$k = \\frac{2.303}{10}\\log\\frac{100}{80} = \\frac{2.303}{10}\\log 1.25 = 0.0223\\ \\text{min}^{-1}$$
$$t_{1/2} = \\frac{0.693}{0.0223} \\approx 31.1\\ \\text{min}$$

**Example 2 (units).** For a reaction $2A \\rightarrow B$, rate $= k[A]^2$ with $k = 1.5\\times10^{-3}$ L mol$^{-1}$ min$^{-1}$. Find the rate when $[A] = 0.4$ mol L$^{-1}$.
$$\\text{rate} = 1.5\\times10^{-3} \\times (0.4)^2 = 2.4\\times10^{-4}\\ \\text{mol L}^{-1}\\text{min}^{-1}$$

**Example 3 (Arrhenius).** A reaction's rate constant doubles when temperature rises from 300 K to 310 K. Estimate $E_a$.
$$\\log 2 = \\frac{E_a}{2.303 \\times 8.314}\\left(\\frac{1}{300} - \\frac{1}{310}\\right) \\Rightarrow E_a \\approx 5.36\\times10^{4}\\ \\text{J mol}^{-1} = 53.6\\ \\text{kJ mol}^{-1}$$

**Example 4 (order from data).** For $A \\rightarrow$ products, doubling $[A]$ quadruples the rate; tripling $[A]$ makes it 9 times faster. Hence rate $\\propto [A]^2$: second order.

**Exam tip:** JEE Main loves asking the units of $k$ and the $t_{1/2}$ formula — memorise the table for orders 0, 1, 2, 3.
"""

EQ_NOTES = """### 1. What is Chemical Equilibrium?
A reversible reaction reaches equilibrium when the rate of the forward reaction equals the rate of the backward reaction. Macroscopically nothing changes — concentrations are constant — but both reactions continue at the molecular level (**dynamic equilibrium**).

For $aA + bB \\rightleftharpoons cC + dD$:
$$K_c = \\frac{[C]^c[D]^d}{[A]^a[B]^b} \\qquad K_p = \\frac{(p_C)^c(p_D)^d}{(p_A)^a(p_B)^b}$$

**Relation between $K_p$ and $K_c$:**
$$K_p = K_c(RT)^{\\Delta n_g} \\quad\\text{where } \\Delta n_g = (c+d)-(a+b)$$

### 2. Characteristics of the Equilibrium Constant
- $K$ is constant at a given temperature; it changes only with temperature.
- Large $K$ ($\\gg 1$): products favoured. Small $K$ ($\\ll 1$): reactants favoured.
- Pure solids and pure liquids do not appear in $K$ expressions (activity = 1).
- If the equation is reversed, $K' = 1/K$; if multiplied by $n$, $K' = K^n$; for consecutive steps, $K_{overall} = K_1 \\times K_2$.
- The reaction quotient $Q$ predicts direction: $Q < K$ forward, $Q > K$ backward, $Q = K$ equilibrium.

### 3. Le Chatelier's Principle
When a system at equilibrium is disturbed, it shifts in the direction that counteracts the disturbance.

| Disturbance | Shift |
|---|---|
| Increase concentration of reactant | Forward |
| Increase concentration of product | Backward |
| Increase pressure (decrease volume) | Side with fewer gas moles |
| Decrease pressure | Side with more gas moles |
| Increase temperature | Endothermic direction |
| Decrease temperature | Exothermic direction |
| Add catalyst | No shift; equilibrium reached faster |

($\\Delta n_g = 0$: pressure change has no effect.)

### 4. Ionic Equilibrium Essentials
**Strong vs weak electrolytes.** Strong acids/bases (HCl, H$_2$SO$_4$, NaOH) dissociate completely; weak ones (CH$_3$COOH, NH$_4$OH) partially, described by the dissociation constant $K_a$ or $K_b$.

**pH scale:**
$$\\text{pH} = -\\log[H_3O^+] \\qquad \\text{pH} + \\text{pOH} = 14 \\text{ at } 25^\\circ\\text{C}$$

**Ostwald's dilution law** for a weak acid: $K_a = \\frac{c\\alpha^2}{1-\\alpha} \\approx c\\alpha^2$ when $\\alpha \\ll 1$, so $\\alpha = \\sqrt{K_a/c}$ — dilution increases dissociation.

**Salt hydrolysis quick results (at 25 °C):**
- Salt of strong acid + strong base (NaCl): pH = 7, no hydrolysis
- Weak acid + strong base (CH$_3$COONa): pH > 7, $pH = 7 + \\frac{1}{2}(pK_a + \\log c)$
- Strong acid + weak base (NH$_4$Cl): pH < 7
- Weak acid + weak base (CH$_3$COONH$_4$): pH depends on relative $K_a$, $K_b$

**Buffer solutions** resist pH change; Henderson–Hasselbalch equation:
$$\\text{pH} = pK_a + \\log\\frac{[\\text{salt}]}{[\\text{acid}]}$$

**Solubility product $K_{sp}$:** for $A_xB_y \\rightleftharpoons xA^{y+} + yB^{x-}$, $K_{sp} = [A^{y+}]^x[B^{x-}]^y$. Precipitation occurs when ionic product > $K_{sp}$. For a 1:1 salt, solubility $s = \\sqrt{K_{sp}}$.

### 5. Solved Examples
**Example 1.** For $N_2 + 3H_2 \\rightleftharpoons 2NH_3$, $\\Delta n_g = 2 - 4 = -2$, so $K_p = K_c(RT)^{-2}$.

**Example 2.** At equilibrium, $[A] = 0.2$, $[B] = 0.4$, $[C] = 0.6$ mol L$^{-1}$ for $A + B \\rightleftharpoons C$.
$$K_c = \\frac{0.6}{0.2 \\times 0.4} = 7.5\\ \\text{L mol}^{-1}$$

**Example 3 (Le Chatelier).** For the exothermic reaction $N_2 + 3H_2 \\rightleftharpoons 2NH_3$, $\\Delta H < 0$:
- High pressure favours NH$_3$ (fewer gas moles)
- Low temperature favours NH$_3$ (exothermic) — but too low slows the rate, hence a catalyst + moderate T (~700 K) in the Haber process

**Example 4 (pH).** Find the pH of 0.001 M HCl: $[H^+] = 10^{-3}$, pH = 3.

**Example 5 (buffer).** A buffer has $[CH_3COOH] = [CH_3COONa]$. Since $pK_a = 4.74$, pH $= 4.74 + \\log 1 = 4.74$.
"""

notes(
    "notes_chemical_kinetics", "Chemistry", "Chemical Kinetics", "Chemical Kinetics",
    ["chemical kinetics", "rate of reaction", "rate law", "rate constant",
     "order of reaction", "molecularity", "integrated rate equation", "first order reaction",
     "half life", "arrhenius equation", "collision theory", "activation energy",
     "zero order reaction", "second order reaction", "catalyst"],
    "Chemical Kinetics — Complete Topic Notes",
    "Detailed original notes: rate of reaction, rate law, order vs molecularity, integrated rate "
    "equations for orders 0/1/2, half-lives, the Arrhenius equation, collision theory and 4 solved examples.",
    CK_NOTES, difficulty="medium",
)

notes(
    "notes_equilibrium", "Chemistry", "Equilibrium", "Chemical Equilibrium",
    ["chemical equilibrium", "equilibrium constant", "kp and kc", "le chatelier's principle",
     "ionic equilibrium", "ph", "buffers", "salt hydrolysis", "solubility product",
     "ostwald dilution law", "henderson hasselbalch", "weak acid", "weak base"],
    "Chemical & Ionic Equilibrium — Complete Topic Notes",
    "Original notes on dynamic equilibrium, $K_c$/$K_p$, Le Chatelier's principle, ionic equilibrium, "
    "pH, buffers, salt hydrolysis and $K_{sp}$, with solved examples.",
    EQ_NOTES, difficulty="medium",
)

CHEM_TH_NOTES = """### 1. Basic Concepts
**System and surroundings.** Open (mass + energy exchange), closed (energy only), isolated (neither).

**State functions** depend only on the current state: $U$, $H$, $S$, $G$, $P$, $V$, $T$. Path functions depend on the route: $q$ (heat) and $w$ (work).

**First law:** $\\Delta U = q + w$ (chemistry convention: $w$ is work done ON the system; expansion work $w = -P_{ext}\\Delta V$).

**Enthalpy:** $H = U + PV$; at constant pressure $q_p = \\Delta H$.

### 2. Thermochemistry
- Exothermic: $\\Delta H < 0$ (heat released); endothermic: $\\Delta H > 0$.
- $\\Delta H = \\sum \\Delta H_f^\\circ(\\text{products}) - \\sum \\Delta H_f^\\circ(\\text{reactants})$
- **Hess's law:** total enthalpy change is the same whether the reaction occurs in one step or several.
- $\\Delta H = \\Delta U + \\Delta n_g RT$ where $\\Delta n_g$ = moles of gaseous products minus reactants.
- Heat capacity: $q = nC\\Delta T$; for ideal gases $C_p - C_v = R$.

### 3. Entropy and the Second Law
Entropy $S$ measures dispersal of energy. For a spontaneous process, $\\Delta S_{universe} = \\Delta S_{system} + \\Delta S_{surroundings} > 0$.

- $\\Delta S_{surr} = -\\Delta H_{sys}/T$ at constant $T$ and $P$
- $\\Delta S^\\circ = \\sum S^\\circ(\\text{products}) - \\sum S^\\circ(\\text{reactants})$
- $S(gas) > S(liquid) > S(solid)$; heating, dissolving, and moles of gas increase $S$.

### 4. Gibbs Free Energy
$$\\Delta G = \\Delta H - T\\Delta S$$
- $\\Delta G < 0$: spontaneous; $\\Delta G > 0$: non-spontaneous; $\\Delta G = 0$: equilibrium
- At equilibrium temperature (phase change): $\\Delta G = 0 \\Rightarrow T = \\Delta H/\\Delta S$
- $\\Delta G^\\circ = -RT\\ln K = -2.303RT\\log K$

**Spontaneity table**
| $\\Delta H$ | $\\Delta S$ | Spontaneity |
|---|---|---|
| − | + | spontaneous at all $T$ |
| + | − | non-spontaneous at all $T$ |
| − | − | spontaneous below $T = \\Delta H/\\Delta S$ |
| + | + | spontaneous above $T = \\Delta H/\\Delta S$ |

### 5. Solved Examples
**Example 1.** For a reaction with $\\Delta H = -92$ kJ and $\\Delta S = -199$ J K$^{-1}$, find the temperature below which it is spontaneous:
$$T = \\frac{\\Delta H}{\\Delta S} = \\frac{-92000}{-199} \\approx 462\\ \\text{K}$$

**Example 2.** Calculate $\\Delta H$ for $CH_4(g) + 2O_2(g) \\rightarrow CO_2(g) + 2H_2O(l)$ using $\\Delta H_f^\\circ$: $CH_4 = -75$, $CO_2 = -394$, $H_2O(l) = -286$ kJ mol$^{-1}$.
$$\\Delta H = [-394 + 2(-286)] - [-75 + 0] = -891\\ \\text{kJ mol}^{-1}$$

**Example 3.** Given $K = 10$ at 298 K: $\\Delta G^\\circ = -2.303(8.314)(298)\\log 10 \\approx -5.7$ kJ mol$^{-1}$.
"""

notes(
    "notes_chemical_thermodynamics", "Chemistry", "Chemical Thermodynamics", "Chemical Thermodynamics",
    ["chemical thermodynamics", "enthalpy", "entropy", "gibbs free energy", "hess's law",
     "first law of thermodynamics", "thermochemistry", "spontaneity", "heat capacity"],
    "Chemical Thermodynamics — Topic Notes",
    "First law, enthalpy, Hess's law, entropy, Gibbs free energy, spontaneity rules and solved examples.",
    CHEM_TH_NOTES, difficulty="medium",
)

EC_NOTES = """### 1. Electrochemical Cells
A **galvanic (voltaic) cell** converts chemical energy to electrical energy via a spontaneous redox reaction. The **anode** is negative (oxidation); the **cathode** is positive (reduction). Electrons flow externally from anode to cathode; internally, ions migrate through the salt bridge (cations toward cathode, anions toward anode).

Cell notation: $Zn|Zn^{2+}||Cu^{2+}|Cu$

### 2. Electrode Potential and EMF
**Standard electrode potential** $E^\\circ$ is measured against the Standard Hydrogen Electrode (SHE, $E^\\circ = 0$) at 298 K, 1 M, 1 bar. Higher (more positive) $E^\\circ$ = stronger oxidising agent.

$$E^\\circ_{cell} = E^\\circ_{cathode} - E^\\circ_{anode}$$

A cell is feasible when $E^\\circ_{cell} > 0$.

### 3. Nernst Equation
For a cell reaction at non-standard conditions:
$$E_{cell} = E^\\circ_{cell} - \\frac{RT}{nF}\\ln Q = E^\\circ_{cell} - \\frac{0.0591}{n}\\log Q \\quad (298\\ \\text{K})$$

For an electrode $M^{n+} + ne^- \\rightarrow M$:
$$E = E^\\circ - \\frac{0.0591}{n}\\log\\frac{1}{[M^{n+}]}$$

At equilibrium, $E_{cell} = 0$ and $Q = K$:
$$\\log K = \\frac{nE^\\circ_{cell}}{0.0591}$$

### 4. Conductance
- Conductivity $\\kappa$ = conductance of a 1 m cube (S m$^{-1}$); molar conductivity $\\Lambda_m = \\kappa \\times V_m$ (S m$^2$ mol$^{-1}$)
- $\\Lambda_m$ increases with dilution (weak electrolytes) toward limiting value $\\Lambda_m^\\circ$
- **Kohlrausch's law:** $\\Lambda_m^\\circ$ = sum of ionic contributions, e.g. $\\Lambda^\\circ(CH_3COOH) = \\Lambda^\\circ(CH_3COONa) + \\Lambda^\\circ(HCl) - \\Lambda^\\circ(NaCl)$
- Degree of dissociation of weak electrolyte: $\\alpha = \\Lambda_m/\\Lambda_m^\\circ$

### 5. Electrolysis and Applications
Faraday's laws: $w = \\frac{MIt}{nF}$, with $F = 96500$ C mol$^{-1}$.

Applications: electroplating, extraction of metals (Al, Na), purification of copper. **Corrosion** is an electrochemical process; prevention by galvanisation, sacrificial anodes, cathodic protection.

### 6. Solved Examples
**Example 1.** For $Zn|Zn^{2+}(0.1M)||Cu^{2+}(1M)|Cu$, $E^\\circ_{cell} = 1.10$ V, $n = 2$:
$$E = 1.10 - \\frac{0.0591}{2}\\log\\frac{[Zn^{2+}]}{[Cu^{2+}]} = 1.10 - \\frac{0.0591}{2}\\log\\frac{0.1}{1} = 1.10 + 0.0296 = 1.13\\ \\text{V}$$

**Example 2.** Equilibrium constant for the Daniel cell ($E^\\circ = 1.10$ V, $n=2$):
$$\\log K = \\frac{2 \\times 1.10}{0.0591} \\approx 37.2 \\Rightarrow K \\approx 10^{37}$$

**Example 3.** Current of 5 A for 1930 s deposits Cu ($M = 63.5$, $n = 2$):
$$w = \\frac{63.5 \\times 5 \\times 1930}{2 \\times 96500} = 3.18\\ \\text{g}$$

**Exam tip:** the Nernst equation with $Q$ written with products over reactants is the single most-used formula in this chapter.
"""

notes(
    "notes_electrochemistry", "Chemistry", "Electrochemistry", "Electrochemistry",
    ["electrochemistry", "galvanic cell", "electrode potential", "nernst equation",
     "conductance", "kohlrausch's law", "electrolysis", "faraday's laws", "corrosion",
     "molar conductivity", "salt bridge", "cell emf"],
    "Electrochemistry — Topic Notes",
    "Galvanic cells, electrode potentials, the Nernst equation, conductance, Kohlrausch's law, "
    "Faraday's laws of electrolysis and solved examples.",
    EC_NOTES, difficulty="medium",
)

SOL_NOTES = """### 1. Concentration Terms
- Molarity $M$ = moles of solute per litre of solution (changes with temperature)
- Molality $m$ = moles of solute per kg of solvent (temperature independent)
- Mole fraction $x$ = moles of component / total moles
- Normality = gram-equivalents per litre; % by mass, ppm

### 2. Vapour Pressure and Raoult's Law
For a solution of volatile liquids: $p_i = x_i p_i^\\circ$ and $p_{total} = p_1^\\circ x_1 + p_2^\\circ x_2$.

Ideal solutions obey Raoult's law at all concentrations ($\\Delta H_{mix} = 0$, $\\Delta V_{mix} = 0$), e.g. benzene + toluene. Positive deviation (acetone + ethanol: higher vapour pressure, lower boiling point) and negative deviation (chloroform + acetone, H-bonding: lower vapour pressure, azeotrope with higher boiling point).

### 3. Colligative Properties
Properties depending on the number of solute particles, not their identity:
1. **Relative lowering of vapour pressure:** $\\frac{p^\\circ - p}{p^\\circ} = x_2$
2. **Elevation of boiling point:** $\\Delta T_b = K_b \\, m$ (for water $K_b = 0.52$ K kg mol$^{-1}$)
3. **Depression of freezing point:** $\\Delta T_f = K_f \\, m$ (for water $K_f = 1.86$ K kg mol$^{-1}$)
4. **Osmotic pressure:** $\\pi = CRT$ — best for biomolecules; hypertonic (shrinks cells), hypotonic (swells), isotonic (no change, e.g. 0.9% saline)

### 4. Abnormal Molar Masses and van't Hoff Factor
For dissociating electrolytes use $i$:
$$i = \\frac{\\text{observed colligative property}}{\\text{calculated (normal) value}} = \\frac{\\text{normal molar mass}}{\\text{abnormal molar mass}}$$
- Dissociation: $i = 1 + (n-1)\\alpha$ (e.g. NaCl: $i \\to 2$; CaCl$_2$: $i \\to 3$)
- Association (e.g. carboxylic acids in benzene, $i < 1$): $i = 1 + (\\frac{1}{n} - 1)\\alpha$

Apply $i$ to all four colligative formulas: $\\Delta T_b = iK_bm$, $\\pi = iCRT$, etc.

### 5. Solved Examples
**Example 1.** 18 g glucose ($M = 180$) in 1 kg water: $m = 0.1$; $\\Delta T_f = 1.86 \\times 0.1 = 0.186$ K, so freezing point $= -0.186^\\circ$C.

**Example 2.** Degree of dissociation of 0.1 M CaCl$_2$ given $\\Delta T_f$(observed) using $i = 1 + 2\\alpha$.

**Example 3.** Isotonic solutions have equal $\\pi$: equate $C_1RT = C_2RT$ to find unknown molar mass.

**Exam tip:** always convert mass % → molality via $m = \\frac{1000 \\times w_2}{M_2 \\times w_1}$ when $w$ is grams of solvent.
"""

notes(
    "notes_solutions", "Chemistry", "Solutions", "Solutions",
    ["solutions", "concentration", "molarity", "molality", "mole fraction", "vapour pressure",
     "raoult's law", "colligative properties", "osmotic pressure", "van't hoff factor",
     "azeotrope", "boiling point elevation", "freezing point depression"],
    "Solutions — Topic Notes",
    "Concentration terms, Raoult's law, ideal/non-ideal solutions, all four colligative properties, "
    "the van't Hoff factor and solved examples.",
    SOL_NOTES, difficulty="medium",
)


AS_NOTES = """### 1. Subatomic Particles and Models
- Thomson: electron discovered (cathode rays); $e/m$ of electron $= 1.76\\times10^{11}$ C kg$^{-1}$ (Thomson); charge $e = 1.602\\times10^{-19}$ C (Millikan oil drop)
- Rutherford: nucleus is tiny, dense, positively charged; most of the atom is empty space; model could not explain atomic stability or line spectra

**Bohr model (hydrogen):** electrons revolve in fixed orbits with quantised angular momentum $mvr = n\\frac{h}{2\\pi}$. Energy of level $n$: $E_n = -13.6\\frac{Z^2}{n^2}$ eV. Transitions emit/absorb photons: $h\\nu = E_2 - E_1$.

**Rydberg formula:** $\\frac{1}{\\lambda} = R_H\\left(\\frac{1}{n_1^2} - \\frac{1}{n_2^2}\\right)$, $R_H = 1.097\\times10^7$ m$^{-1}$. Lyman (UV, to $n=1$), Balmer (visible, to $n=2$), Paschen (IR, to $n=3$).

### 2. Quantum Mechanics
**de Broglie:** $\\lambda = \\frac{h}{mv} = \\frac{h}{p}$. **Heisenberg uncertainty:** $\\Delta x \\cdot \\Delta p \\geq \\frac{h}{4\\pi}$.

**Schrödinger picture:** electrons occupy orbitals described by quantum numbers:
- $n$: principal (size, energy); 1, 2, 3...
- $l$: azimuthal (shape); 0 to $n-1$ (s, p, d, f)
- $m_l$: magnetic (orientation); $-l$ to $+l$
- $m_s$: spin; $\\pm\\frac{1}{2}$

Nodes: number of nodes $= n - 1$ (angular nodes $= l$, radial nodes $= n - l - 1$).

### 3. Electronic Configuration
**Aufbau order:** $1s\\,2s\\,2p\\,3s\\,3p\\,4s\\,3d\\,4p\\,5s\\,4d\\,5p\\,6s...$
**Pauli:** no two electrons share all four quantum numbers. **Hund's rule:** fill degenerate orbitals singly first.

Exceptions: $Cr = [Ar]3d^54s^1$ (not $3d^44s^2$), $Cu = [Ar]3d^{10}4s^1$ — half-filled and fully filled d-subshells are extra stable.

### 4. Photoelectric Effect
$\\frac{1}{2}mv^2 = h\\nu - h\\nu_0 = h(\\nu - \\nu_0)$; threshold frequency $\\nu_0$; kinetic energy depends on frequency, intensity only changes electron count.

### 5. Solved Examples
**Example 1.** Energy of the $n=2$ level of hydrogen: $E_2 = -13.6/4 = -3.4$ eV.

**Example 2.** Wavelength when hydrogen falls from $n=3$ to $n=2$ (H$_\\alpha$): $\\frac{1}{\\lambda} = R(\\frac{1}{4} - \\frac{1}{9}) = \\frac{5R}{36}$, $\\lambda \\approx 656.3$ nm.

**Example 3.** de Broglie wavelength of a 1 kg ball at 100 m s$^{-1}$: $\\lambda = h/mv \\approx 6.6\\times10^{-36}$ m — immeasurably small, so macroscopic objects show no wave nature.

**Example 4.** Maximum electrons in $n = 3$: $\\sum 2n^2$ up to 3 = 18. Electrons with $l = 2$ in $n=4$: 5 orbitals $\\times$ 2 = 10.
"""

notes(
    "notes_atomic_structure", "Chemistry", "Atomic Structure", "Atomic Structure",
    ["atomic structure", "structure of atom", "bohr model", "quantum mechanics", "orbitals",
     "electronic configuration", "photoelectric effect", "de broglie", "heisenberg",
     "quantum numbers", "hydrogen spectrum"],
    "Atomic Structure — Topic Notes",
    "Bohr model and hydrogen spectrum, quantum numbers, electronic configuration rules with "
    "exceptions, de Broglie and Heisenberg, photoelectric effect and solved examples.",
    AS_NOTES, difficulty="medium",
)

KIN_NOTES = """### 1. Describing Motion
**Distance** (scalar, path length) vs **displacement** (vector, change in position). **Speed** = distance/time; **velocity** = displacement/time (both instantaneous and average forms). Acceleration $a = dv/dt$.

### 2. Uniformly Accelerated Motion (UAM)
The three equations (valid only when acceleration is constant):
$$v = u + at \\qquad s = ut + \\tfrac{1}{2}at^2 \\qquad v^2 = u^2 + 2as$$

**Free fall:** $a = g = 9.8$ m s$^{-2}$ downward; time of flight, maximum height and range for vertical projection.

### 3. Graphs
- $x$-$t$ graph: slope = velocity; curvature = acceleration
- $v$-$t$ graph: slope = acceleration; area = displacement
- $a$-$t$ graph: area = change in velocity

### 4. Relative Velocity
Velocity of A relative to B: $\\vec{v}_{AB} = \\vec{v}_A - \\vec{v}_B$. For objects moving along a line, subtract with signs; for rain/man problems resolve vectors.

### 5. Solved Examples
**Example 1.** A car accelerates from rest at $2$ m s$^{-2}$ for $5$ s: $v = 10$ m s$^{-1}$; $s = \\frac{1}{2}(2)(25) = 25$ m.

**Example 2.** Ball thrown up at $19.6$ m s$^{-1}$: time to top $= u/g = 2$ s; total flight $= 4$ s; max height $= u^2/2g = 19.6$ m.

**Example 3.** Relative velocity of a $20$ m s$^{-1}$ east car passing a $15$ m s$^{-1}$ east car: $5$ m s$^{-1}$ east.

**Exam tip:** for a body starting from rest with constant acceleration, distances in successive seconds are in the ratio $1 : 3 : 5 : 7...$ (odd numbers).
"""

notes(
    "notes_kinematics", "Physics", "Kinematics", "Kinematics",
    ["kinematics", "motion in a straight line", "uniform acceleration", "equations of motion",
     "relative velocity", "graphs of motion", "free fall", "projectile motion", "displacement",
     "velocity", "acceleration"],
    "Kinematics (Motion in a Straight Line) — Topic Notes",
    "Displacement vs distance, equations of uniformly accelerated motion, motion graphs, relative "
    "velocity, free fall and solved examples.",
    KIN_NOTES, difficulty="easy",
)

LOM_NOTES = """### 1. Newton's Laws
**First law (inertia):** a body remains at rest or in uniform motion unless a net external force acts. Mass measures inertia.

**Second law:** $\\vec{F} = m\\vec{a} = \\frac{d\\vec{p}}{dt}$; impulse $J = F\\Delta t = \\Delta p$ (area under F–t graph).

**Third law:** action–reaction pairs are equal, opposite, and act on DIFFERENT bodies — they never cancel.

### 2. Free Body Diagrams and Applications
- Weight $mg$ acts vertically down; normal reaction perpendicular to the surface
- Tension pulls along a string, away from the body; ideal strings have the same tension throughout
- Spring force: Hooke's law $F = kx$
- Friction: static $f_s \\leq \\mu_s N$ (self-adjusting), kinetic $f_k = \\mu_k N$; friction opposes relative motion or its tendency

**Connected bodies:** write $F = ma$ per body along the direction of motion. For a pulley with masses $m_1 > m_2$:
$$a = \\frac{(m_1 - m_2)g}{m_1 + m_2} \\qquad T = \\frac{2m_1m_2g}{m_1 + m_2}$$

### 3. Pseudo Forces (Non-Inertial Frames)
In an accelerating frame, add a pseudo force $-m\\vec{a}_{frame}$. Apparent weight in a lift: $N = m(g \\pm a)$ (upward accelerating → heavier; downward accelerating → lighter; free fall → weightless).

### 4. Equilibrium
A body is in equilibrium when $\\sum \\vec{F} = 0$ (translational). Static vs dynamic equilibrium.

### 5. Solved Examples
**Example 1.** Force needed to accelerate a $1000$ kg car at $3$ m s$^{-2}$ against $500$ N friction: $F = ma + f = 3000 + 500 = 3500$ N.

**Example 2.** Block on a rough horizontal surface ($\\mu_s = 0.4$, $m = 5$ kg): $f_{s,max} = 0.4 \\times 5 \\times 9.8 = 19.6$ N. A 15 N push does not move it; static friction is exactly 15 N.

**Example 3.** Apparent weight in a lift accelerating down at $2$ m s$^{-2}$ for a $60$ kg person: $N = m(g - a) = 60 \\times 7.8 = 468$ N ($47.8$ kgf).

**Exam tip:** always draw the FBD first, choose axes along and perpendicular to motion, and apply $F_{net} = ma$ separately along each axis.
"""

notes(
    "notes_laws_of_motion", "Physics", "Laws of Motion", "Laws of Motion",
    ["laws of motion", "newton's laws", "friction", "pseudo force", "free body diagram",
     "tension", "normal reaction", "impulse", "inertia", "connected bodies", "pulley",
     "apparent weight"],
    "Laws of Motion — Topic Notes",
    "Newton's three laws, FBD method, friction, connected-body pulley problems, pseudo forces and "
    "apparent weight, with solved examples.",
    LOM_NOTES, difficulty="medium",
)

CE_NOTES = """### 1. Current and Drift Velocity
Current $I = dQ/dt$; conventional current direction = direction positive charges would move. Drift velocity $v_d = \\frac{I}{neA}$ (n = electron density). Mobility $\\mu = v_d/E$. Relation: $I = neAv_d$.

### 2. Ohm's Law and Resistance
$V = IR$. Resistance $R = \\rho\\frac{l}{A}$; resistivity $\\rho$ depends on material and temperature: $\\rho(T) = \\rho_0[1 + \\alpha(T - T_0)]$.

Series: $R = R_1 + R_2 + ...$; parallel: $\\frac{1}{R} = \\sum\\frac{1}{R_i}$.

### 3. Cells and Circuits
EMF $\\varepsilon$ = open-circuit terminal voltage. Terminal voltage $V = \\varepsilon - Ir$ (discharging). Cells in series/parallel; grouping for maximum power transfer.

### 4. Kirchhoff's Laws
- **Junction (KCL):** $\\sum I_{in} = \\sum I_{out}$ (charge conservation)
- **Loop (KVL):** algebraic sum of potential changes around any closed loop = 0 (energy conservation)

Sign convention: moving with current through a resistor → drop $-IR$; through a cell from − to + → rise $+\\varepsilon$.

### 5. Measuring Instruments
- **Wheatstone bridge:** balanced when $\\frac{P}{Q} = \\frac{R}{S}$ (galvanometer reads zero)
- **Meter bridge** and **potentiometer:** compare emfs without drawing current
- **Ammeter:** galvanometer + small shunt, connected in series; **voltmeter:** galvanometer + large series resistance, connected in parallel

### 6. Heating Effect and Power
$$P = VI = I^2R = \\frac{V^2}{R} \\qquad H = I^2Rt \\text{ (joules; 1 kWh = 3.6\\times10^6 J)}$$

### 7. Solved Examples
**Example 1.** Resistivity $\\rho = 1.6\\times10^{-8}$ $\\Omega$m wire, $l = 2$ m, $A = 4\\times10^{-6}$ m$^2$: $R = \\rho l/A = 8\\times10^{-3}$ $\\Omega$.

**Example 2.** Two $6\\ \\Omega$ resistors in parallel: $R = 3\\ \\Omega$.

**Example 3.** Power of a $220$ V, $100$ W bulb: $R = V^2/P = 484\\ \\Omega$; operating current $= P/V = 0.45$ A.

**Example 4.** In a balanced Wheatstone bridge with $P = 2$, $Q = 4$, $R = 6$: $S = R \\times Q/P = 12\\ \\Omega$.

**Exam tip:** in mixed networks, collapse series/parallel from the far end first; redrawing the circuit is always worth the time.
"""

notes(
    "notes_current_electricity", "Physics", "Current Electricity", "Current Electricity",
    ["current electricity", "ohm's law", "resistance", "resistivity", "series and parallel circuits",
     "kirchhoff's laws", "wheatstone bridge", "potentiometer", "cells and emf", "drift velocity",
     "heating effect of current", "electrical power"],
    "Current Electricity — Topic Notes",
    "Drift velocity, Ohm's law, resistance networks, Kirchhoff's laws, cells, measuring instruments, "
    "heating effect and solved examples.",
    CE_NOTES, difficulty="medium",
)

ES_NOTES = """### 1. Coulomb's Law and Electric Field
$$F = \\frac{1}{4\\pi\\varepsilon_0}\\frac{q_1q_2}{r^2} \\qquad k = 9\\times10^9\\ \\text{N m}^2\\text{C}^{-2}$$
Like charges repel; unlike attract. Electric field of a point charge: $E = \\frac{kq}{r^2}$ (radially out for positive). Field lines start on +, end on −; never cross; density ∝ field strength.

**Superposition:** total field = vector sum of fields of individual charges.

### 2. Electric Potential
Potential $V = \\frac{kq}{r}$ (scalar!); potential difference $V_B - V_A = -\\int_A^B \\vec{E}\\cdot d\\vec{l}$. Work done by external agent moving charge slowly: $W = q\\Delta V$.

Dipole: field on axial line $E = \\frac{2kp}{r^3}$ (p = dipole moment), on equatorial line $E = \\frac{kp}{r^3}$; potential on equatorial line = 0. Torque $\\vec{\\tau} = \\vec{p}\\times\\vec{E}$; potential energy $U = -\\vec{p}\\cdot\\vec{E}$.

### 3. Gauss's Law
$$\u03c6_E = \\oint \\vec{E}\\cdot d\\vec{A} = \\frac{q_{enclosed}}{\\varepsilon_0}$$
Applications: line charge $E = \\frac{\\lambda}{2\\pi\\varepsilon_0 r}$; infinite sheet $E = \\frac{\\sigma}{2\\varepsilon_0}$; conducting shell: field outside = point charge at centre, field inside = 0.

### 4. Capacitors
$C = \\frac{Q}{V} = \\frac{\\varepsilon_0 A}{d}$ for parallel plates. Energy stored $U = \\frac{1}{2}CV^2 = \\frac{Q^2}{2C}$. Dielectric: $C' = KC$; energy with battery connected increases, with battery removed decreases.

Series: $\\frac{1}{C} = \\sum\\frac{1}{C_i}$; parallel: $C = \\sum C_i$.

### 5. Solved Examples
**Example 1.** Force between two $1\\ \\mu$C charges $1$ m apart: $F = 9\\times10^9 \\times 10^{-12} = 9\\times10^{-3}$ N (repulsive if both positive).

**Example 2.** Potential at $0.3$ m from a $5$ nC charge: $V = \\frac{9\\times10^9 \\times 5\\times10^{-9}}{0.3} = 150$ V.

**Example 3.** Capacitor $4\\ \\mu$F at $100$ V stores $U = \\frac{1}{2} \\times 4\\times10^{-6} \\times 10^4 = 0.02$ J.

**Example 4.** Three capacitors $2$, $3$, $6$ $\\mu$F in parallel: $C = 11\\ \\mu$F; in series: $C = 1\\ \\mu$F.

**Exam tip:** potential is a scalar — just add; field is a vector — watch directions. Most Gauss's-law answers in JEE come from the three standard geometries above.
"""

notes(
    "notes_electrostatics", "Physics", "Electrostatics", "Electrostatics",
    ["electrostatics", "coulomb's law", "electric field", "electric potential", "gauss's law",
     "dipole", "capacitor", "capacitance", "dielectric", "electric flux"],
    "Electrostatics — Topic Notes",
    "Coulomb's law, fields and potentials of charge distributions, dipoles, Gauss's law applications, "
    "capacitors and energy storage, with solved examples.",
    ES_NOTES, difficulty="medium",
)

DI_NOTES = """### 1. Definite Integral as a Limit
$$\\int_a^b f(x)\\,dx = \\lim_{h\\to0} h\\sum_{r=1}^{n} f(a + rh), \\quad h = \\frac{b-a}{n}$$
Also equals the area under $y = f(x)$ between $x = a$ and $x = b$ (counted negative below the axis).

### 2. Fundamental Theorem of Calculus
If $F'(x) = f(x)$: $$\\int_a^b f(x)\\,dx = F(b) - F(a)$$

### 3. Properties You Must Memorise
- $\\int_a^b f\\,dx = \\int_a^b f(a+b-x)\\,dx$  (king property)
- $\\int_0^a f(x)\\,dx = \\int_0^a f(a-x)\\,dx$
- $\\int_{-a}^{a} f\\,dx = 2\\int_0^a f\\,dx$ if $f$ is even; $0$ if $f$ is odd
- $\\int_0^{2a} f\\,dx = \\int_0^{a}[f(x) + f(2a-x)]\\,dx$
- $\\int_a^b f = -\\int_b^a f$; additivity $\\int_a^b = \\int_a^c + \\int_c^b$

### 4. Standard Results
- $\\int_0^{\\pi/2}\\sin^2x\\,dx = \\int_0^{\\pi/2}\\cos^2x\\,dx = \\frac{\\pi}{4}$
- $\\int_0^{\\pi/2}\\sin^n x\\,dx$ reduction: $I_n = \\frac{n-1}{n}I_{n-2}$, $I_0 = \\pi/2$, $I_1 = 1$
- Wallis formula products for even/odd powers
- $\\int_0^{\\pi/2}\\log\\sin x\\,dx = -\\frac{\\pi}{2}\\log 2$

### 5. Area Under Curves
Area between $y = f(x) \\geq 0$, x-axis, $x=a$, $x=b$ is $\\int_a^b f\\,dx$; between two curves: $\\int_a^b (f - g)\\,dx$ with $f \\geq g$. Find intersection points first.

### 6. Solved Examples
**Example 1.** $\\int_0^{\\pi/2}\\frac{\\sin x}{\\sin x + \\cos x}dx$: use the king property with $x \\to \\frac{\\pi}{2} - x$; adding the two forms gives $2I = \\int_0^{\\pi/2}1\\,dx = \\frac{\\pi}{2}$, so $I = \\frac{\\pi}{4}$.

**Example 2.** $\\int_{-1}^{1}x^3\\,dx = 0$ (odd integrand over symmetric interval).

**Example 3.** $\\int_0^{1}x(1-x)^{99}dx$: by $\\int_0^a f(x)=\\int_0^a f(a-x)$, equals $\\int_0^1 x^{99}(1-x)\\,dx = \\frac{1}{100} - \\frac{1}{101} = \\frac{1}{10100}$.

**Example 4.** Area between $y = x^2$ and $y = x$: intersections at $0, 1$; area $= \\int_0^1 (x - x^2)dx = \\frac{1}{2} - \\frac{1}{3} = \\frac{1}{6}$.

**Exam tip:** whenever the limits are 0 to $\\pi/2$ with $\\sin/\\cos$ mixtures, try the king property before integrating directly.
"""

notes(
    "notes_definite_integration", "Mathematics", "Integral Calculus", "Definite Integration",
    ["definite integration", "integration", "fundamental theorem of calculus",
     "properties of definite integrals", "area under curve", "wallis formula", "king property",
     "even odd functions", "reduction formula"],
    "Definite Integration — Topic Notes",
    "FTC, the essential definite-integral properties (including the king property), Wallis-type "
    "results, area computations and solved examples.",
    DI_NOTES, difficulty="medium",
)

PROB_NOTES = """### 1. Foundations
Sample space $S$; event $E$; $P(E) = \\frac{n(E)}{n(S)}$ for equally likely outcomes. $0 \\leq P(E) \\leq 1$; $P(\\bar{E}) = 1 - P(E)$; addition rule $P(A\\cup B) = P(A) + P(B) - P(A\\cap B)$.

### 2. Conditional Probability and Independence
$$P(A|B) = \\frac{P(A\\cap B)}{P(B)} \\qquad P(A\\cap B) = P(A)\\,P(B|A)$$
Independent events: $P(A\\cap B) = P(A)P(B)$; for three events independence is pairwise AND mutual.

### 3. Total Probability and Bayes' Theorem
With a partition $E_1, ..., E_n$:
$$P(A) = \\sum_i P(E_i)\\,P(A|E_i) \\qquad P(E_i|A) = \\frac{P(E_i)P(A|E_i)}{\\sum_j P(E_j)P(A|E_j)}$$

### 4. Random Variables and Distributions
- **Binomial:** $P(X = r) = {n\\choose r}p^rq^{n-r}$; mean $np$, variance $npq$
- **Poisson** (rare events): $P(X=r) = \\frac{e^{-\\lambda}\\lambda^r}{r!}$
- Expectation: $E(X) = \\sum x_i p_i$; variance $= E(X^2) - [E(X)]^2$

### 5. Solved Examples
**Example 1.** Two dice: $P(\\text{sum } 7) = 6/36 = 1/6$.

**Example 2.** $P(A) = 0.5$, $P(B) = 0.3$, $P(A\\cap B) = 0.15$: since $0.5 \\times 0.3 = 0.15$, A and B are independent; $P(A\\cup B) = 0.65$.

**Example 3.** Bayes: a disease affects 1% of a population; a test is 99% accurate. $P(\\text{disease}|+)= \\frac{0.99\\times0.01}{0.99\\times0.01 + 0.01\\times0.99} = 0.5$ — the base rate matters!

**Example 4.** Binomial with $n = 10$, $p = 0.5$: mean $= 5$, variance $= 2.5$.

**Exam tip:** "at least one" = $1 - P(\\text{none})$ is the fastest route in most complementary-counting problems.
"""

notes(
    "notes_probability", "Mathematics", "Statistics and Probability", "Probability",
    ["probability", "conditional probability", "bayes theorem", "random variable",
     "binomial distribution", "addition and multiplication theorem", "independent events",
     "expected value", "variance"],
    "Probability — Topic Notes",
    "Conditional probability, total probability, Bayes' theorem, binomial and Poisson distributions, "
    "expectation and variance, with solved examples.",
    PROB_NOTES, difficulty="medium",
)

MD_NOTES = """### 1. Matrices
A matrix $A = [a_{ij}]_{m\\times n}$. Types: row, column, square, diagonal, scalar, identity, zero, symmetric ($A^T = A$), skew-symmetric ($A^T = -A$; diagonal elements zero).

**Operations:** addition (same order), scalar multiplication, multiplication $AB$ defined when columns of A = rows of B; in general $AB \\neq BA$; $AB = 0$ does not imply $A = 0$ or $B = 0$.

**Transpose facts:** $(AB)^T = B^TA^T$; $(A^T)^T = A$.

**Inverse:** $A^{-1}$ exists iff $|A| \\neq 0$ (non-singular); $A^{-1} = \\frac{1}{|A|}\\,\\text{adj}(A)$; $(AB)^{-1} = B^{-1}A^{-1}$.

### 2. Determinants
- $|A^T| = |A|$; $|AB| = |A||B|$; $|kA_{n\\times n}| = k^n|A|$; $|A^{-1}| = 1/|A|$
- Cofactor expansion along any row/column
- Area of triangle with vertices $(x_1,y_1),(x_2,y_2),(x_3,y_3)$: $\\frac{1}{2}\\begin{vmatrix} x_1&y_1&1\\\\ x_2&y_2&1\\\\ x_3&y_3&1\\end{vmatrix}$

### 3. Solving Linear Systems (Cramer / Inverse)
For $AX = B$ with unique solution: $x_i = \\frac{|A_i|}{|A|}$ where $A_i$ replaces column $i$ with $B$. Consistency: unique solution if $|A| \\neq 0$; no/infinite solutions if $|A| = 0$.

### 4. Solved Examples
**Example 1.** If $A = \\begin{pmatrix}1&2\\\\3&4\\end{pmatrix}$, $|A| = 4 - 6 = -2$; $A^{-1} = \\frac{1}{-2}\\begin{pmatrix}4&-2\\\\-3&1\\end{pmatrix}$.

**Example 2.** $|2A|$ for a $3\\times3$ matrix with $|A| = 5$: $2^3 \\times 5 = 40$.

**Example 3.** Solve $x + y = 3$, $x - y = 1$: $|A| = -2$, $x = 2$, $y = 1$.

**Exam tip:** for determinant evaluation, look for row/column operations that create zeros (factoring common factors out as you go); for $A^n$ problems, diagonalisation or pattern spotting saves time.
"""

notes(
    "notes_matrices_determinants", "Mathematics", "Matrices and Determinants", "Matrices and Determinants",
    ["matrices", "determinants", "matrix operations", "inverse of a matrix", "adjoint",
     "rank of a matrix", "system of linear equations", "cramer's rule", "symmetric matrix"],
    "Matrices & Determinants — Topic Notes",
    "Matrix types and algebra, determinants and their properties, inverse and adjoint, solving linear "
    "systems and solved examples.",
    MD_NOTES, difficulty="medium",
)


# ─────────────────────────────────────────────────────────────────────────────
# REVISION MATERIALS — formula sheets & quick revision (original)
# ─────────────────────────────────────────────────────────────────────────────

revision(
    "rev_ck_formula", "Chemistry", "Chemical Kinetics", "Chemical Kinetics",
    ["chemical kinetics", "rate law", "order of reaction", "half life", "arrhenius equation",
     "integrated rate equation", "rate constant"],
    "Chemical Kinetics — Formula Sheet & Flash Revision",
    "One-glance formula sheet: rate laws, units of k, half-lives and the Arrhenius equation.",
    """### Rate & Rate Law
- rate $= k[A]^x[B]^y$; overall order $= x + y$
- Units of $k$: (mol L$^{-1}$)$^{1-n}$ s$^{-1}$ → 0th: mol L$^{-1}$s$^{-1}$, 1st: s$^{-1}$, 2nd: L mol$^{-1}$s$^{-1}$

### Integrated Laws & Half-Lives
- Zero order: $[A]=[A]_0-kt$; $t_{1/2} = \\frac{[A]_0}{2k}$
- First order: $k=\\frac{2.303}{t}\\log\\frac{[A]_0}{[A]}$; $t_{1/2}=\\frac{0.693}{k}$
- Second order: $\\frac{1}{[A]}=\\frac{1}{[A]_0}+kt$; $t_{1/2}=\\frac{1}{k[A]_0}$
- Fraction left after n half-lives (1st order): $(1/2)^n$

### Arrhenius & Collision Theory
- $k = Ae^{-E_a/RT}$; $\\log\\frac{k_2}{k_1}=\\frac{E_a}{2.303R}(\\frac{1}{T_1}-\\frac{1}{T_2})$
- Catalyst lowers $E_a$; $k = PZe^{-E_a/RT}$

### Flash Facts
- Order from experiment; molecularity for elementary steps only
- Radioactive decay is first order: $N = N_0e^{-\\lambda t}$
- $t_{1/2}$ of 1st order is independent of $[A]_0$""",
)

revision(
    "rev_eq_formula", "Chemistry", "Equilibrium", "Chemical Equilibrium",
    ["chemical equilibrium", "equilibrium constant", "le chatelier's principle", "ph", "buffers",
     "solubility product", "salt hydrolysis"],
    "Equilibrium — Formula Sheet & Flash Revision",
    "Quick-reference for $K_c$, $K_p$, Le Chatelier shifts, pH and $K_{sp}$.",
    """### Equilibrium Constants
- $K_c = \\frac{[C]^c[D]^d}{[A]^a[B]^b}$; $K_p = K_c(RT)^{\\Delta n_g}$
- Reverse: $K'=1/K$; multiply by n: $K'=K^n$; steps multiply: $K=K_1K_2$
- $Q<K$: forward; $Q>K$: backward

### Le Chatelier (memorise the table)
- ↑[reactant] → forward; ↑[product] → backward
- ↑P → fewer gas moles; ↑T → endothermic side; catalyst → no shift

### pH & Buffers
- pH $= -\\log[H^+]$, pH + pOH $= 14$ (25 °C)
- Weak acid: $\\alpha = \\sqrt{K_a/c}$ (Ostwald)
- Henderson: pH $= pK_a + \\log\\frac{[salt]}{[acid]}$

### Ksp
- $A_xB_y$: $K_{sp} = [A^{y+}]^x[B^{x-}]^y$; precipitate when ionic product $> K_{sp}$
- 1:1 salt: $s = \\sqrt{K_{sp}}$; 1:2 salt: $K_{sp} = 4s^3$""",
)

revision(
    "rev_physics_formula_core", "Physics", "General", "Core Physics Formula Sheet",
    ["mechanics", "laws of motion", "work energy power", "current electricity", "electrostatics",
     "kinematics", "formula sheet", "thermodynamics"],
    "JEE Physics Core — Master Formula Sheet",
    "Cross-topic formula sheet covering mechanics, electricity and thermal physics essentials.",
    """### Kinematics
- $v = u + at$, $s = ut + \\frac{1}{2}at^2$, $v^2 = u^2 + 2as$

### Laws of Motion & Energy
- $F = ma = \\frac{dp}{dt}$; impulse $J = \\Delta p$
- Friction: $f_k = \\mu_k N$; static $f_s \\le \\mu_s N$
- $W = Fs\\cos\\theta$; $KE = \\frac{1}{2}mv^2$; $PE = mgh$; power $P = Fv$

### Electrostatics
- $F = \\frac{kq_1q_2}{r^2}$; $E = \\frac{kq}{r^2}$; $V = \\frac{kq}{r}$
- Capacitor: $C = \\varepsilon_0 A/d$; $U = \\frac{1}{2}CV^2$; dielectric $C \\to KC$

### Current Electricity
- $V = IR$; $R = \\rho l/A$; series/parallel combinations
- Kirchhoff: KCL $\\sum I = 0$; KVL $\\sum V = 0$
- $P = VI = I^2R = V^2/R$; 1 kWh $= 3.6\\times10^6$ J

### Thermal
- $\\Delta Q = mc\\Delta T$; first law $\\Delta U = Q - W$
- Carnot efficiency $= 1 - \\frac{T_c}{T_h}$""",
)

revision(
    "rev_maths_formula_core", "Mathematics", "General", "Core Maths Formula Sheet",
    ["definite integration", "probability", "matrices", "complex numbers", "vectors",
     "formula sheet", "limits"],
    "JEE Maths Core — Master Formula Sheet",
    "Cross-topic formula sheet: limits, integrals, probability, matrices and vectors.",
    """### Limits & Derivatives
- $\\lim_{x\\to0}\\frac{\\sin x}{x} = 1$; $\\lim_{x\\to0}(1+x)^{1/x} = e$; L'Hôpital for 0/0, ∞/∞

### Definite Integration
- King property: $\\int_a^b f(x)dx = \\int_a^b f(a+b-x)dx$
- Even/odd over $[-a,a]$: $2\\int_0^a$ / $0$
- Area between curves: $\\int_a^b (f - g)dx$

### Probability
- $P(A|B) = \\frac{P(A\\cap B)}{P(B)}$; Bayes: $P(E_i|A) = \\frac{P(E_i)P(A|E_i)}{\\sum_j P(E_j)P(A|E_j)}$
- Binomial: $P(r) = {n\\choose r}p^rq^{n-r}$; mean $np$, var $npq$

### Matrices
- $|kA_n| = k^n|A|$; $|AB| = |A||B|$; $A^{-1} = \\frac{1}{|A|}\\text{adj}\\,A$

### Vectors
- $\\vec{a}\\cdot\\vec{b} = |a||b|\\cos\\theta$; $|\\vec{a}\\times\\vec{b}| = |a||b|\\sin\\theta$
- Scalar triple $[\\vec a\\ \\vec b\\ \\vec c]$ = volume of parallelepiped""",
)


# ─────────────────────────────────────────────────────────────────────────────
# PRACTICE QUESTION SETS — original questions (EKLAVYA_ORIGINAL)
# ─────────────────────────────────────────────────────────────────────────────

practice(
    "prac_chemical_kinetics", "Chemistry", "Chemical Kinetics", "Chemical Kinetics",
    ["chemical kinetics", "rate of reaction", "rate law", "order of reaction", "molecularity",
     "first order reaction", "half life", "arrhenius equation"],
    "Chemical Kinetics — Mixed Difficulty Practice Set",
    "10 original MCQs across easy, medium and hard difficulty with step-by-step solutions.",
    [
        q("ck_01", "For a first order reaction, the units of the rate constant are:",
          opt("mol L$^{-1}$ s$^{-1}$", "s$^{-1}$", "L mol$^{-1}$ s$^{-1}$", "mol$^{-2}$ L$^2$ s$^{-1}$"),
          "B", "Rate $= k[A]^1$, so $k = \\text{rate}/[A]$ giving units of s$^{-1}$ for first order.",
          "easy"),
        q("ck_02", "The rate law for a reaction is rate $= k[A][B]^2$. If the concentration of A is doubled and B is halved, the rate becomes:",
          opt("Doubled", "Halved", "Unchanged", "Quadrupled"),
          "B", "New rate $= k(2A)(B/2)^2 = 2kA \\cdot B^2/4 = \\frac{1}{2}kAB^2$ — half the original rate.",
          "medium"),
        q("ck_03", "A first-order reaction has $t_{1/2} = 30$ min. After 90 min, the fraction of reactant remaining is:",
          opt("1/8", "1/6", "1/4", "1/3"),
          "A", "90 min = 3 half-lives; fraction left $= (1/2)^3 = 1/8$.",
          "easy"),
        q("ck_04", "For the elementary reaction $2NO + O_2 \\rightarrow 2NO_2$, the molecularity is:",
          opt("2", "3", "1", "0"),
          "B", "Three particles (2 NO + 1 O$_2$) collide in the elementary step, so molecularity = 3.",
          "medium"),
        q("ck_05", "The activation energy of a reaction is 50 kJ mol$^{-1}$. A catalyst provides an alternate path with $E_a = 30$ kJ mol$^{-1}$. The rate of the catalysed reaction relative to the uncatalysed one at the same temperature is approximately:",
          opt("Same", "Decreases", "Increases by factor $e^{20000/RT}$", "Increases by factor $e^{30000/RT}$"),
          "C", "Lowering $E_a$ by 20 kJ multiplies $k$ by $e^{\\Delta E_a/RT} = e^{20000/RT}$.",
          "hard"),
        q("ck_06", "A zero-order reaction has $k = 2.0\\times10^{-3}$ mol L$^{-1}$ s$^{-1}$. Starting from 0.5 mol L$^{-1}$, the time for the concentration to fall to 0.1 mol L$^{-1}$ is:",
          opt("100 s", "200 s", "250 s", "400 s"),
          "B", "$t = \\frac{[A]_0 - [A]}{k} = \\frac{0.5 - 0.1}{2.0\\times10^{-3}} = 200$ s.",
          "medium"),
        q("ck_07", "Which of the following statements about the order of reaction is TRUE?",
          opt("It is always equal to the sum of stoichiometric coefficients",
              "It can be fractional or negative",
              "It is always a whole number",
              "It equals the molecularity"),
          "B", "Order is experimental; fractional and negative orders exist. Molecularity is theoretical and integral.",
          "easy"),
        q("ck_08", "The rate constant of a reaction is $1.5\\times10^{-4}$ s$^{-1}$ at 300 K and $3.0\\times10^{-4}$ s$^{-1}$ at 310 K. The activation energy is closest to (R = 8.314 J mol$^{-1}$K$^{-1}$):",
          opt("21 kJ mol$^{-1}$", "42 kJ mol$^{-1}$", "53 kJ mol$^{-1}$", "106 kJ mol$^{-1}$"),
          "C", "$E_a = \\frac{2.303R\\log(k_2/k_1)}{(1/T_1 - 1/T_2)} = \\frac{2.303(8.314)\\log 2}{(1/300 - 1/310)} \\approx 5.36\\times10^4$ J mol$^{-1}$.",
          "hard"),
        q("ck_09", "For a second order reaction $2A \\rightarrow$ products, the half-life is proportional to:",
          opt("$[A]_0$", "$1/[A]_0$", "Independent of $[A]_0$", "$[A]_0^2$"),
          "B", "Second order: $t_{1/2} = 1/(k[A]_0)$.",
          "easy"),
        q("ck_10", "Radioactive decay follows first-order kinetics. If a sample's activity falls from 800 to 50 counts per minute in 2 hours, its half-life is:",
          opt("20 min", "30 min", "40 min", "60 min"),
          "B", "800 → 50 is a factor of 16 = $2^4$, i.e. 4 half-lives in 120 min, so $t_{1/2} = 30$ min.",
          "medium"),
    ],
    pyq_chapters=["Chemical Kinetics"],
)

practice(
    "prac_equilibrium", "Chemistry", "Equilibrium", "Chemical Equilibrium",
    ["chemical equilibrium", "equilibrium constant", "le chatelier's principle", "ph",
     "buffers", "solubility product", "ionic equilibrium"],
    "Chemical Equilibrium — Mixed Difficulty Practice Set",
    "8 original MCQs with step-by-step solutions covering $K_c$, Le Chatelier, pH and $K_{sp}$.",
    [
        q("eq_01", "For $N_2(g) + 3H_2(g) \\rightleftharpoons 2NH_3(g)$, the correct relationship between $K_p$ and $K_c$ is:",
          opt("$K_p = K_c(RT)^2$", "$K_p = K_c(RT)^{-2}$", "$K_p = K_c$", "$K_p = K_c(RT)^4$"),
          "B", "$\\Delta n_g = 2 - 4 = -2$, so $K_p = K_c(RT)^{-2}$.",
          "easy"),
        q("eq_02", "For the exothermic reaction $2SO_2(g) + O_2(g) \\rightleftharpoons 2SO_3(g)$, the yield of $SO_3$ is increased by:",
          opt("Increasing temperature", "Decreasing pressure", "Increasing pressure and decreasing temperature", "Adding a catalyst"),
          "C", "High pressure favours fewer gas moles (2 vs 3); low temperature favours the exothermic direction. A catalyst only speeds attainment.",
          "medium"),
        q("eq_03", "The pH of a $10^{-3}$ M HCl solution is:",
          opt("3", "11", "2", "7"),
          "A", "Strong acid fully ionised: pH $= -\\log(10^{-3}) = 3$.",
          "easy"),
        q("eq_04", "For a sparingly soluble salt $AB_2$, the solubility product $K_{sp}$ in terms of solubility $s$ is:",
          opt("$s^2$", "$4s^3$", "$2s^3$", "$s^3$"),
          "B", "$AB_2 \\rightleftharpoons A^{2+} + 2B^-$ gives $K_{sp} = [A^{2+}][B^-]^2 = s(2s)^2 = 4s^3$.",
          "medium"),
        q("eq_05", "A buffer of $CH_3COOH$ ($pK_a = 4.74$) and $CH_3COONa$ with $[salt]/[acid] = 10$ has pH:",
          opt("3.74", "4.74", "5.74", "6.74"),
          "C", "pH $= pK_a + \\log(10) = 4.74 + 1 = 5.74$.",
          "medium"),
        q("eq_06", "At equilibrium, a 1 L flask holds 0.4 mol $PCl_5$, 0.2 mol $PCl_3$ and 0.6 mol $Cl_2$ for $PCl_5 \\rightleftharpoons PCl_3 + Cl_2$. The value of $K_c$ is:",
          opt("0.3", "0.6", "1.2", "3.0"),
          "A", "$K_c = \\frac{[PCl_3][Cl_2]}{[PCl_5]} = \\frac{0.2 \\times 0.6}{0.4} = 0.3$ mol L$^{-1}$.",
          "medium"),
        q("eq_07", "The conjugate base of $HSO_4^-$ is:",
          opt("$H_2SO_4$", "$SO_4^{2-}$", "$H_2O$", "$SO_3$"),
          "B", "Loss of one proton from $HSO_4^-$ gives $SO_4^{2-}$.",
          "easy"),
        q("eq_08", "Dilution of a weak acid solution:",
          opt("Increases its degree of dissociation", "Decreases its degree of dissociation",
              "Does not change dissociation", "Increases the pH decrease"),
          "A", "Ostwald: $\\alpha = \\sqrt{K_a/c}$ — as $c$ decreases, $\\alpha$ increases.",
          "hard"),
    ],
    pyq_chapters=["Equilibrium"],
)

practice(
    "prac_current_electricity", "Physics", "Current Electricity", "Current Electricity",
    ["current electricity", "ohm's law", "resistance", "kirchhoff's laws", "cells and emf",
     "wheatstone bridge", "electrical power"],
    "Current Electricity — Mixed Difficulty Practice Set",
    "8 original MCQs covering Ohm's law, networks, Kirchhoff and power.",
    [
        q("ce_01", "A wire of resistance $R$ is stretched uniformly to double its length. Its new resistance is:",
          opt("$2R$", "$4R$", "$R/2$", "$R$"),
          "B", "Doubling length halves area (volume constant), so $R' = \\rho(2l)/(A/2) = 4R$.",
          "medium"),
        q("ce_02", "Three resistors of $6\\ \\Omega$ each are connected in parallel. The equivalent resistance is:",
          opt("18 $\\Omega$", "2 $\\Omega$", "3 $\\Omega$", "0.5 $\\Omega$"),
          "B", "$1/R = 3/6 = 1/2$, so $R = 2\\ \\Omega$.",
          "easy"),
        q("ce_03", "A cell of emf 12 V and internal resistance $1\\ \\Omega$ is connected to a $5\\ \\Omega$ load. The terminal voltage is:",
          opt("12 V", "10 V", "11 V", "2 V"),
          "B", "Current $I = 12/6 = 2$ A; $V = 12 - 2(1) = 10$ V.",
          "easy"),
        q("ce_04", "In a Wheatstone bridge, $P = 4\\ \\Omega$, $Q = 8\\ \\Omega$, $R = 6\\ \\Omega$. For balance, $S$ must be:",
          opt("3 $\\Omega$", "6 $\\Omega$", "12 $\\Omega$", "24 $\\Omega$"),
          "C", "Balance: $P/Q = R/S \\Rightarrow S = R \\cdot Q/P = 6 \\times 2 = 12\\ \\Omega$.",
          "medium"),
        q("ce_05", "The power dissipated in a resistor is $P$. If the current through it is doubled (resistance fixed), the new power is:",
          opt("$2P$", "$4P$", "$P/2$", "$P$"),
          "B", "$P = I^2R$, so doubling $I$ quadruples power.",
          "easy"),
        q("ce_06", "Kirchhoff's junction rule is a statement of conservation of:",
          opt("Energy", "Charge", "Momentum", "Power"),
          "B", "KCL: charge cannot accumulate at a junction — conservation of charge.",
          "easy"),
        q("ce_07", "An electric heater draws 10 A at 220 V. The energy consumed in 5 hours is:",
          opt("1.1 kWh", "11 kWh", "2.2 kWh", "22 kWh"),
          "B", "$E = VIt = 220 \\times 10 \\times 5 = 11$ kWh.",
          "medium"),
        q("ce_08", "The drift velocity of electrons in a conductor of cross-section $A$ carrying current $I$ with electron density $n$ is:",
          opt("$neA/I$", "$I/(neA)$", "$nAI/e$", "$I \\cdot neA$"),
          "B", "Current density $J = I/A = nev_d$, so $v_d = I/(neA)$.",
          "medium"),
    ],
    pyq_chapters=["Current Electricity"],
)

practice(
    "prac_laws_of_motion", "Physics", "Laws of Motion", "Laws of Motion",
    ["laws of motion", "newton's laws", "friction", "impulse", "connected bodies", "pseudo force"],
    "Laws of Motion — Mixed Difficulty Practice Set",
    "8 original MCQs on Newton's laws, friction and connected bodies.",
    [
        q("lom_01", "A force of 10 N acts on a body of mass 5 kg. Its acceleration is:",
          opt("0.5 m s$^{-2}$", "2 m s$^{-2}$", "50 m s$^{-2}$", "5 m s$^{-2}$"),
          "B", "Newton's 2nd law: $a = F/m = 10/5 = 2$ m s$^{-2}$.",
          "easy"),
        q("lom_02", "A block of mass 2 kg rests on a rough horizontal surface with $\\mu_s = 0.5$. The minimum force to start it moving is (g = 10 m s$^{-2}$):",
          opt("5 N", "10 N", "20 N", "15 N"),
          "B", "$f_{s,max} = \\mu_s mg = 0.5 \\times 2 \\times 10 = 10$ N.",
          "medium"),
        q("lom_03", "A 60 kg person stands in a lift accelerating upward at $2$ m s$^{-2}$. The apparent weight is (g = 10 m s$^{-2}$):",
          opt("480 N", "600 N", "720 N", "60 N"),
          "C", "$N = m(g+a) = 60 \\times 12 = 720$ N.",
          "medium"),
        q("lom_04", "Action and reaction forces always:",
          opt("Cancel each other", "Act on the same body", "Act on different bodies", "Are zero"),
          "C", "Newton's 3rd law pairs act on different bodies, so they never cancel on a single body.",
          "easy"),
        q("lom_05", "Two blocks of 3 kg and 2 kg are pushed with a 20 N force on a frictionless surface. The contact force between them is:",
          opt("8 N", "12 N", "20 N", "4 N"),
          "A", "Acceleration $= 20/5 = 4$ m s$^{-2}$; the 2 kg block needs $2 \\times 4 = 8$ N from the 3 kg block.",
          "hard"),
        q("lom_06", "Impulse equals the change in:",
          opt("Kinetic energy", "Momentum", "Force", "Acceleration"),
          "B", "$J = F\\Delta t = \\Delta p$ — the impulse–momentum theorem.",
          "easy"),
        q("lom_07", "A 0.05 kg bullet moving at 400 m s$^{-1}$ stops in a block in 0.01 s. The average force on the block is:",
          opt("2000 N", "1000 N", "500 N", "4000 N"),
          "A", "$F = \\Delta p/\\Delta t = 0.05 \\times 400/0.01 = 2000$ N.",
          "medium"),
        q("lom_08", "On a frictionless inclined plane at angle $\\theta$, the acceleration of a sliding block is:",
          opt("$g\\sin\\theta$", "$g\\cos\\theta$", "$g$", "$g\\tan\\theta$"),
          "A", "Component of gravity along the plane: $mg\\sin\\theta$; with no friction, $a = g\\sin\\theta$.",
          "easy"),
    ],
    pyq_chapters=["Laws of Motion"],
)

practice(
    "prac_definite_integration", "Mathematics", "Integral Calculus", "Definite Integration",
    ["definite integration", "integration", "properties of definite integrals", "area under curve"],
    "Definite Integration — Mixed Difficulty Practice Set",
    "8 original MCQs on definite-integral properties, FTC and areas.",
    [
        q("di_01", "$\\int_0^{\\pi/2}\\frac{\\sqrt{\\sin x}}{\\sqrt{\\sin x} + \\sqrt{\\cos x}}dx$ equals:",
          opt("$\\pi/4$", "$\\pi/2$", "$\\pi$", "0"),
          "A", "King property: substituting $x \\to \\pi/2 - x$ shows $I = \\pi/2 - I$, so $I = \\pi/4$.",
          "medium"),
        q("di_02", "$\\int_{-2}^{2}(x^3 + x)\\,dx$ equals:",
          opt("0", "4", "8", "12"),
          "A", "The integrand is odd and the interval is symmetric: the integral is 0.",
          "easy"),
        q("di_03", "$\\int_0^1(3x^2 + 2x + 1)\\,dx$ equals:",
          opt("1", "2", "3", "4"),
          "C", "$[x^3 + x^2 + x]_0^1 = 3$.",
          "easy"),
        q("di_04", "The area bounded by $y = x^2$ and $y = 2x$ is:",
          opt("4/3", "8/3", "2/3", "1/3"),
          "A", "Curves meet at $x = 0, 2$; area $= \\int_0^2(2x - x^2)dx = 4 - \\frac{8}{3} = \\frac{4}{3}$.",
          "medium"),
        q("di_05", "$\\frac{d}{dx}\\int_0^x \\frac{dt}{1 + t^2}$ equals:",
          opt("$\\frac{1}{1+x^2}$", "$\\tan^{-1}x$", "$\\frac{x}{1+x^2}$", "$\\frac{1}{1-x^2}$"),
          "A", "By the FTC, differentiating the integral of $f$ from 0 to $x$ returns $f(x)$.",
          "easy"),
        q("di_06", "$\\int_0^{\\pi/2}\\sin^2x\\,dx$ equals:",
          opt("$\\pi/2$", "$\\pi/4$", "1", "2"),
          "B", "Standard result: average of $\\sin^2$ over a quarter period is $1/2$, giving $\\pi/4$.",
          "medium"),
        q("di_07", "If $\\int_0^a f(x)\\,dx = 4$, then $\\int_0^a f(a-x)\\,dx$ equals:",
          opt("4", "0", "8", "$a - 4$"),
          "A", "By the property $\\int_0^a f(x)dx = \\int_0^a f(a-x)dx$.",
          "easy"),
        q("di_08", "$\\int_0^{\\pi} x\\sin x\\,dx$ equals:",
          opt("$\\pi$", "0", "$-\\pi$", "$2\\pi$"),
          "A", "Integration by parts: $[-x\\cos x + \\sin x]_0^{\\pi} = \\pi$.",
          "hard"),
    ],
    pyq_chapters=["Definite Integration", "Indefinite Integration"],
)

practice(
    "prac_probability", "Mathematics", "Statistics and Probability", "Probability",
    ["probability", "conditional probability", "bayes theorem", "binomial distribution",
     "independent events", "random variable"],
    "Probability — Mixed Difficulty Practice Set",
    "8 original MCQs on conditional probability, Bayes and distributions.",
    [
        q("pb_01", "Two fair dice are thrown. $P(\\text{sum} = 7)$ is:",
          opt("1/6", "1/12", "1/9", "7/36"),
          "A", "Six favourable outcomes out of 36: (1,6), (2,5), (3,4), (4,3), (5,2), (6,1).",
          "easy"),
        q("pb_02", "If $P(A) = 0.4$, $P(B) = 0.5$ and $P(A\\cap B) = 0.2$, then $P(A|B)$ is:",
          opt("0.4", "0.5", "0.2", "0.1"),
          "A", "$P(A|B) = P(A\\cap B)/P(B) = 0.2/0.5 = 0.4$.",
          "easy"),
        q("pb_03", "A bag has 3 red and 2 blue balls. Two balls are drawn without replacement. $P(\\text{both red})$ is:",
          opt("3/10", "9/25", "3/5", "6/25"),
          "A", "$\\frac{3}{5} \\times \\frac{2}{4} = \\frac{3}{10}$.",
          "medium"),
        q("pb_04", "For a binomial distribution with $n = 100$, $p = 0.2$, the mean and variance are:",
          opt("20 and 16", "20 and 20", "16 and 20", "20 and 4"),
          "A", "Mean $np = 20$; variance $npq = 100 \\times 0.2 \\times 0.8 = 16$.",
          "medium"),
        q("pb_05", "Three fair coins are tossed. The probability of at least one head is:",
          opt("1/8", "7/8", "3/8", "1/2"),
          "B", "$P(\\text{at least one H}) = 1 - P(\\text{all T}) = 1 - 1/8 = 7/8$.",
          "easy"),
        q("pb_06", "Events $A$ and $B$ satisfy $P(A\\cup B) = 0.8$, $P(A) = 0.5$, $P(B) = 0.4$. Events $A$ and $B$ are:",
          opt("Mutually exclusive", "Independent", "Neither independent nor mutually exclusive", "Both independent and mutually exclusive"),
          "C", "$P(A\\cap B) = 0.5 + 0.4 - 0.8 = 0.1$. Since $0.1 \\neq 0$, not mutually exclusive; since $0.1 \\neq 0.5 \\times 0.4 = 0.2$, not independent.",
          "hard"),
        q("pb_07", "A random variable $X$ takes values 1, 2, 3 each with probability $\\frac{1}{3}$. $E(X^2)$ is:",
          opt("2", "14/3", "4", "7/3"),
          "B", "$E(X^2) = \\frac{1}{3}(1 + 4 + 9) = \\frac{14}{3}$.",
          "medium"),
        q("pb_08", "A disease has prevalence 0.5%. A test detects it with 99% sensitivity and 95% specificity. $P(\\text{disease}|+)$ is closest to:",
          opt("90%", "50%", "9%", "1%"),
          "A", "Bayes: $\\frac{0.99 \\times 0.005}{0.99 \\times 0.005 + 0.05 \\times 0.995} \\approx 0.0904$.",
          "hard"),
    ],
    pyq_chapters=["Probability"],
)

practice(
    "prac_matrices_determinants", "Mathematics", "Matrices and Determinants", "Matrices and Determinants",
    ["matrices", "determinants", "inverse of a matrix", "system of linear equations", "adjoint"],
    "Matrices & Determinants — Mixed Difficulty Practice Set",
    "8 original MCQs on determinants, inverses and linear systems.",
    [
        q("md_01", "If $A = \\begin{pmatrix}2&0\\\\0&3\\end{pmatrix}$, then $|A|$ is:",
          opt("5", "6", "1", "0"),
          "B", "$|A| = 2 \\times 3 - 0 = 6$.",
          "easy"),
        q("md_02", "If $A$ is a $3\\times3$ matrix with $|A| = 2$, then $|2A|$ is:",
          opt("4", "8", "16", "6"),
          "C", "$|kA_n| = k^n|A|$: $2^3 \\times 2 = 16$.",
          "medium"),
        q("md_03", "If $A$ and $B$ are invertible matrices of the same order, $(AB)^{-1}$ equals:",
          opt("$A^{-1}B^{-1}$", "$B^{-1}A^{-1}$", "$AB$", "$(BA)^{-1}$ only"),
          "B", "Reverse-order rule for inverses.",
          "easy"),
        q("md_04", "The system $x + y = 3$, $2x + 2y = 5$ has:",
          opt("A unique solution", "No solution", "Infinitely many solutions", "Exactly two solutions"),
          "B", "Lines are parallel and distinct — inconsistent system.",
          "medium"),
        q("md_05", "The inverse of $A = \\begin{pmatrix}1&2\\\\3&4\\end{pmatrix}$ is:",
          opt("$\\begin{pmatrix}4&-2\\\\-3&1\\end{pmatrix}$", "$\\frac{1}{2}\\begin{pmatrix}4&-2\\\\-3&1\\end{pmatrix}$", "$-\\frac{1}{2}\\begin{pmatrix}4&-2\\\\-3&1\\end{pmatrix}$", "$\\begin{pmatrix}4&2\\\\3&1\\end{pmatrix}$"),
          "C", "$|A| = -2$, adj$(A) = \\begin{pmatrix}4&-2\\\\-3&1\\end{pmatrix}$, so $A^{-1} = -\\frac{1}{2}\\begin{pmatrix}4&-2\\\\-3&1\\end{pmatrix}$.",
          "medium"),
        q("md_06", "A square matrix $A$ with $A^T = -A$ is called:",
          opt("Symmetric", "Skew-symmetric", "Orthogonal", "Singular"),
          "B", "Definition of a skew-symmetric matrix.",
          "easy"),
        q("md_07", "If $\\begin{vmatrix} a & b \\\\ c & d \\end{vmatrix} = 5$, then $\\begin{vmatrix} 2a & 2b \\\\ 2c & 2d \\end{vmatrix}$ equals:",
          opt("10", "20", "40", "5"),
          "B", "Factoring 2 from each row (or column): $2 \\times 2 \\times 5 = 20$.",
          "medium"),
        q("md_08", "For a consistent system $AX = B$ to have a unique solution:",
          opt("$|A| = 0$", "$|A| \\neq 0$", "$B = 0$", "$A$ must be symmetric"),
          "B", "Non-singular coefficient matrix gives a unique solution by Cramer's rule.",
          "easy"),
    ],
    pyq_chapters=["Matrices and Determinants", "Matrices & Determinants"],
)


def main():
    out = os.path.join(
        os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
        "data", "study_materials.json",
    )
    payload = {
        "version": 1,
        "materials": MATERIALS,
    }
    with open(out, "w", encoding="utf-8") as f:
        json.dump(payload, f, indent=1, ensure_ascii=False)
    counts = {}
    for m in MATERIALS:
        counts[m["material_type"]] = counts.get(m["material_type"], 0) + 1
    print(f"Wrote {len(MATERIALS)} materials to {out}")
    print("By type:", counts)


if __name__ == "__main__":
    main()
